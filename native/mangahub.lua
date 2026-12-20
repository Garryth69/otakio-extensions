-- @id otakio.mangahub
-- @name MangaHub network
-- @lang en
-- @version 1
-- @nsfw false
-- @baseUrl https://manganel.me
-- Native Otakio extension: the MangaHub mirror network (MangaNel, MangaFox.fun, MangaHere.onl, MangaReader.site,
-- MangaOnline.fun). All mirrors share one GraphQL API; each mirror has its own catalog key. Like keiyoushi's MangaHub
-- theme (Apache-2.0), Otakio sends an access key with each request, and decrypts the page list when the site sends it
-- AES-GCM encrypted (the key comes from the site's own /api/chapter-crypto, the same one its reader uses).
-- mangahub.io itself sits behind a Cloudflare challenge, so it is not included.

local U = Engines.util

local band, bor, bxor = bit.band, bit.bor, bit.bxor
local lshift, rshift = bit.lshift, bit.rshift
local byte, char, find, match, gsub = string.byte, string.char, string.find, string.match, string.gsub
local sub = string.rawsub or string.sub -- byte-based: utils.lua makes string.sub UTF-8 aware
local concat = table.concat

local THUMB = "https://thumb.mghcdn.com/"
local IMG = "https://imgx.mghcdn.com/"

local function str(v)
	return type(v) == "string" and v ~= "" and v or nil
end

-------------------------------------------------------------------------------
-- AES (encryption only: GCM decryption is AES-CTR; the auth tag is not checked)
-------------------------------------------------------------------------------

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

-------------------------------------------------------------------------------
-- Sources
-------------------------------------------------------------------------------

local seed = 0
do
	-- the sandbox has no clock: mix the table address into the seed so each run gets its own key
	for c in string.gmatch(tostring({}), "%x") do
		seed = (seed * 16 + tonumber(c, 16)) % 2147483647
	end
end

local function randomKey()
	local t = {}
	for i = 1, 32 do
		seed = (seed * 16807 + i) % 2147483647
		t[i] = string.format("%x", seed % 16)
	end
	return concat(t)
end

local function gqlString(s)
	s = gsub(s or "", "\\", "\\\\")
	s = gsub(s, '"', '\\"')
	return (gsub(s, "[%c]", " "))
end

local function build(name, id, x, mirrors)
	local base = mirrors[1]
	local p = U.newParser({id = id, name = name, baseUrl = base, lang = "en", version = 1, engine = "native"}, {})
	local key = randomKey()

	local function post(host, query)
		return Http.request({url = host .. "/graphql", method = "POST", body = Json.encode({query = query}), contentType = "json",
			headers = {Accept = "application/json", Referer = host .. "/", ["x-mhub-access"] = key},
			cookie = "mhub_access=" .. key})
	end

	-- tries each mirror in turn; on an API error (bad key, rate limit) a new access key is made once
	local function gql(query)
		for attempt = 1, 2 do
			local apiError = false
			for _, host in ipairs(mirrors) do
				local data = Json.decode(post(host, query) or "", 4000)
				if type(data) == "table" and type(data.data) == "table" and next(data.data) and not data.errors then
					base = host
					return data.data
				end
				if type(data) == "table" and data.errors then
					apiError = true
					break
				end
			end
			if not apiError then
				break
			end
			key = randomKey()
		end
		return {}
	end

	local function list(dt, order, query, page)
		local q = string.format('{search(x:%s,q:"%s",genre:"all",mod:%s,offset:%d){rows{title,slug,image}}}',
			x, gqlString(query or ""), order, (page - 1) * 30)
		local data = gql(q)
		local rows = type(data.search) == "table" and type(data.search.rows) == "table" and data.search.rows or {}
		for _, m in ipairs(rows) do
			if type(m) == "table" and str(m.slug) and str(m.title) then
				U.addManga(dt, p, m.title, base .. "/manga/" .. m.slug, str(m.image) and (THUMB .. m.image) or nil)
			end
		end
		dt.NoPages = #rows < 30
	end

	function p:getPopularManga(page, dt)
		list(dt, "POPULAR", "", page)
	end

	function p:getLatestManga(page, dt)
		list(dt, "LATEST", "", page)
	end

	function p:searchManga(query, page, dt)
		list(dt, "POPULAR", Engines.decodeSearch(query), page)
	end

	local function num(v)
		v = tonumber(v) or 0
		return v == math.floor(v) and tostring(math.floor(v)) or tostring(v)
	end

	local function genres(v)
		local out = {}
		for g in string.gmatch(str(v) or "", "[^,]+") do
			g = U.trim(g)
			if g ~= "" then
				out[#out + 1] = g
			end
		end
		return out
	end

	function p:getChapters(manga, dt)
		local slug = match(manga.Link or "", "/manga/([^/?#]+)")
		if not slug then
			return
		end
		local data = gql(string.format(
			'{manga(x:%s,slug:"%s"){title,slug,status,image,author,artist,genres,description,alternativeTitle,chapters{number,title,date}}}',
			x, gqlString(slug)))
		local m = type(data.manga) == "table" and data.manga or {}
		local status = m.status == "ongoing" and "Ongoing" or m.status == "completed" and "Completed" or nil
		dt.Description = Engines.buildInfo({Author = str(m.author), Artist = str(m.artist), Status = status,
			Genres = genres(m.genres)}, str(m.description) or "")
		if str(m.image) then
			manga.NewImageLink = Http.image(THUMB .. m.image, base .. "/")
		end
		-- the API lists chapters oldest first, as Otakio stores them
		for i, c in ipairs(type(m.chapters) == "table" and m.chapters or {}) do
			if type(c) == "table" and c.number then
				local n = num(c.number)
				local title = gsub(str(c.title) or "", "%s+", " ")
				local chName
				if title ~= "" and find(title, n, 1, true) then
					chName = title
				elseif title ~= "" then
					chName = "Chapter " .. n .. " - " .. title
				else
					chName = "Chapter " .. n
				end
				dt[#dt + 1] = {Name = chName, Link = base .. "/chapter/" .. slug .. "/chapter-" .. n,
					Date = str(c.date) and sub(c.date, 1, 10) or nil, Pages = {}, Manga = manga}
			end
			if i % 300 == 0 then
				coroutine.yield(false)
			end
		end
	end

	local function decryptPages(pages)
		-- enc:v1:<keyId>:<iv>:<tag>:<ciphertext>, all base64url
		local keyId, iv, _, ct = match(pages, "^enc:v1:([^:]*):([^:]*):([^:]*):([^:]*)")
		if not keyId then
			return nil
		end
		local raw = Http.get(base .. "/api/chapter-crypto", {Accept = "application/json", Referer = base .. "/",
			["x-mhub-access"] = key})
		local c = Json.decode(raw or "", 100)
		if type(c) ~= "table" then
			return nil
		end
		local k = type(c.keys) == "table" and str(c.keys[keyId]) or
			((c.keyId == nil or c.keyId == keyId) and str(c.key)) or nil
		if not k then
			return nil
		end
		return gcmDecrypt(Http.base64decode(k), Http.base64decode(iv), Http.base64decode(ct))
	end

	function p:prepareChapter(chapter, dt)
		local slug, n = match(chapter.Link or "", "/chapter/([^/]+)/chapter%-([%d%.]+)")
		if not slug then
			return
		end
		local data = gql(string.format('{chapter(x:%s,slug:"%s",number:%s){pages,mangaID,number}}', x, gqlString(slug), n))
		local pages = type(data.chapter) == "table" and str(data.chapter.pages)
		if not pages then
			return
		end
		if sub(pages, 1, 6) == "enc:v1" then
			pages = decryptPages(pages)
			if not pages then
				return
			end
		end
		local j = Json.decode(pages, 2000)
		if type(j) ~= "table" then
			return
		end
		local paths = {}
		if type(j.i) == "table" then
			local prefix = str(j.p) or ""
			for _, f in ipairs(j.i) do
				paths[#paths + 1] = prefix .. tostring(f)
			end
		elseif #j > 0 then
			for _, f in ipairs(j) do
				paths[#paths + 1] = tostring(f)
			end
		else
			-- {"1": "...", "2": "..."}
			local keys = {}
			for k in pairs(j) do
				keys[#keys + 1] = k
			end
			table.sort(keys, function(a, b) return (tonumber(a) or 0) < (tonumber(b) or 0) end)
			for _, k in ipairs(keys) do
				paths[#paths + 1] = tostring(j[k])
			end
		end
		for _, path in ipairs(paths) do
			if find(path, "^https?://") then
				dt[#dt + 1] = path
			else
				dt[#dt + 1] = IMG .. gsub(path, "^/", "")
			end
		end
	end

	function p:loadChapterPage(link, dt)
		dt.Link = Http.image(link, base .. "/")
	end

	return p
end

build("MangaNel", "OTAKIO_MANGANEL", "mn05", {"https://manganel.me", "https://mangakakalot.fun", "https://1manga.co",
	"https://onemanga.info"})
build("MangaFox.fun", "OTAKIO_MANGAFOXFUN", "mf01", {"https://mangafox.fun"})
build("MangaHere.onl", "OTAKIO_MANGAHEREONL", "mh01", {"https://mangahere.onl"})
build("MangaReader.site", "OTAKIO_MANGAREADERSITE", "mr01", {"https://mangareader.site", "https://mangapanda.onl"})
build("MangaOnline.fun", "OTAKIO_MANGAONLINEFUN", "m02", {"https://mangaonline.fun", "https://mangatoday.fun"})
