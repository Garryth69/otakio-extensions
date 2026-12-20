-- @id otakio.mangatv
-- @name Manga TV
-- @lang es
-- @version 1
-- @nsfw false
-- @baseUrl https://mangatv.net
-- Native Otakio extension: Manga TV, a Spanish site on the MangaThemesia theme. Lists and chapters come from the
-- theme engine; the reader gets the page list AES-GCM encrypted, with the key given next to it in a packed script
-- (the same reader as Lector Hentai). Otakio unpacks and decrypts it like the site's own reader does.

local U = Engines.util
local BASE = "https://mangatv.net"

local band, bor, bxor = bit.band, bit.bor, bit.bxor
local lshift, rshift = bit.lshift, bit.rshift
local byte, char, find, match, gsub, gmatch = string.byte, string.char, string.find, string.match, string.gsub,
	string.gmatch
local sub = string.rawsub or string.sub
local concat = table.concat

local function str(v)
	return type(v) == "string" and v ~= "" and v or nil
end

-------------------------------------------------------------------------------
-- Packer and AES (GCM decryption is AES-CTR; the auth tag is not checked)
-------------------------------------------------------------------------------

-- word -> number in the packer's base (0-9, a-z, A-Z)
local function fromBase(word, base)
	local n = 0
	for i = 1, #word do
		local c = byte(word, i)
		local d
		if c >= 48 and c <= 57 then
			d = c - 48
		elseif c >= 97 and c <= 122 then
			d = c - 87
		elseif c >= 65 and c <= 90 then
			d = c - 29
		else
			return nil
		end
		if d >= base then
			return nil
		end
		n = n * base + d
	end
	return n
end

local function unpackJs(js)
	local payload, base, count, words = match(js, "}%('(.-)',%s*(%d+),%s*(%d+),%s*'(.-)'%.split%('|'%)")
	if not payload then
		return js
	end
	base = tonumber(base)
	payload = gsub(payload, "\\(.)", "%1")
	local k = {}
	local i = 0
	for w in gmatch(words .. "|", "([^|]*)|") do
		k[i] = w
		i = i + 1
	end
	return (gsub(payload, "[%w_]+", function(w)
		local n = fromBase(w, base)
		local r = n and k[n]
		if r and r ~= "" then
			return r
		end
	end))
end

local SBOX = {}
do
	-- build the S-box from GF(2^8) inverses
	local p, q = 1, 1
	local function rotl8(x, s)
		return band(bor(lshift(x, s), rshift(x, 8 - s)), 0xff)
	end
	repeat
		p = band(bxor(p, lshift(p, 1), band(p, 0x80) ~= 0 and 0x1b or 0), 0xff)
		q = bxor(q, lshift(q, 1))
		q = bxor(q, lshift(q, 2))
		q = bxor(q, lshift(q, 4))
		q = band(q, 0xff)
		if band(q, 0x80) ~= 0 then
			q = bxor(q, 0x09)
		end
		SBOX[p] = bxor(q, rotl8(q, 1), rotl8(q, 2), rotl8(q, 3), rotl8(q, 4), 0x63)
	until p == 1
	SBOX[0] = 0x63
end

local function xtime(x)
	x = lshift(x, 1)
	if x >= 0x100 then
		x = bxor(x, 0x11b)
	end
	return x
end

local function expandKey(key)
	local nk = #key / 4
	local nr = nk + 6
	local w = {}
	for i = 1, #key do
		w[i - 1] = byte(key, i)
	end
	local rcon = 1
	for i = nk, 4 * (nr + 1) - 1 do
		local t0, t1, t2, t3 = w[(i - 1) * 4], w[(i - 1) * 4 + 1], w[(i - 1) * 4 + 2], w[(i - 1) * 4 + 3]
		if i % nk == 0 then
			t0, t1, t2, t3 = bxor(SBOX[t1], rcon), SBOX[t2], SBOX[t3], SBOX[t0]
			rcon = xtime(rcon)
		elseif nk > 6 and i % nk == 4 then
			t0, t1, t2, t3 = SBOX[t0], SBOX[t1], SBOX[t2], SBOX[t3]
		end
		local b = (i - nk) * 4
		w[i * 4], w[i * 4 + 1], w[i * 4 + 2], w[i * 4 + 3] =
			bxor(w[b], t0), bxor(w[b + 1], t1), bxor(w[b + 2], t2), bxor(w[b + 3], t3)
	end
	return w, nr
end

-- encrypts the 16-byte block in s (0-based array), in place
local function encryptBlock(s, w, nr)
	for i = 0, 15 do
		s[i] = bxor(s[i], w[i])
	end
	local t = {}
	for r = 1, nr do
		-- SubBytes + ShiftRows
		for c = 0, 3 do
			for row = 0, 3 do
				t[c * 4 + row] = SBOX[s[((c + row) % 4) * 4 + row]]
			end
		end
		-- MixColumns (not in the last round)
		if r < nr then
			for c = 0, 3 do
				local a0, a1, a2, a3 = t[c * 4], t[c * 4 + 1], t[c * 4 + 2], t[c * 4 + 3]
				local x = bxor(a0, a1, a2, a3)
				s[c * 4] = bxor(a0, x, xtime(bxor(a0, a1)))
				s[c * 4 + 1] = bxor(a1, x, xtime(bxor(a1, a2)))
				s[c * 4 + 2] = bxor(a2, x, xtime(bxor(a2, a3)))
				s[c * 4 + 3] = bxor(a3, x, xtime(bxor(a3, a0)))
			end
		else
			for i = 0, 15 do
				s[i] = t[i]
			end
		end
		local k = r * 16
		for i = 0, 15 do
			s[i] = bxor(s[i], w[k + i])
		end
	end
end

-- AES-GCM decryption without tag check: CTR mode starting at counter 2 (12-byte IV)
local function gcmDecrypt(key, iv, data)
	if #iv ~= 12 or (#key ~= 16 and #key ~= 24 and #key ~= 32) then
		return nil
	end
	local w, nr = expandKey(key)
	local out = {}
	local counter = 2
	local block = {}
	for off = 1, #data, 16 do
		for i = 1, 12 do
			block[i - 1] = byte(iv, i)
		end
		block[12] = band(rshift(counter, 24), 0xff)
		block[13] = band(rshift(counter, 16), 0xff)
		block[14] = band(rshift(counter, 8), 0xff)
		block[15] = band(counter, 0xff)
		encryptBlock(block, w, nr)
		local n = math.min(16, #data - off + 1)
		local part = {}
		for i = 1, n do
			part[i] = char(bxor(byte(data, off + i - 1), block[i - 1]))
		end
		out[#out + 1] = concat(part)
		counter = counter + 1
		if counter % 64 == 0 then
			coroutine.yield(false)
		end
	end
	return concat(out)
end

local p = Engines.MangaThemesia({
	id = "OTAKIO_MANGATV",
	name = "Manga TV",
	baseUrl = BASE,
	lang = "es",
	version = 1,
	nsfw = false,
	extension = "otakio.mangatv",
	mangaUrlDirectory = "/lista",
})

function p:prepareChapter(chapter, dt)
	local html = Http.get(U.absolute(BASE, chapter.Link), {Referer = BASE .. "/"})
	local js
	for script in gmatch(html, "<script[^>]*>(.-)</script>") do
		if find(script, "eval(function(p,a,c,k,e,d)", 1, true) and find(script, "ReaderBlob", 1, true) then
			js = unpackJs(script)
			break
		end
	end
	local raw = js and match(js, "ReaderBlob%.start%((%b{})%)")
	local blob = raw and Json.decode(raw, 200)
	if type(blob) ~= "table" or not str(blob.k) or not str(blob.iv) or not str(blob.c) then
		return
	end
	local ct = Http.base64decode(blob.c)
	-- the last 16 bytes are the GCM tag
	local plain = gcmDecrypt(Http.base64decode(blob.k), Http.base64decode(blob.iv), sub(ct, 1, #ct - 16))
	local pages = plain and Json.decode(plain, 500)
	for _, url in ipairs(type(pages) == "table" and type(pages.p) == "table" and pages.p or {}) do
		if str(url) then
			dt[#dt + 1] = sub(url, 1, 2) == "//" and ("https:" .. url) or url
		end
	end
end

function p:loadChapterPage(link, dt)
	dt.Link = Http.image(link, BASE .. "/")
end

return p
