-- @id otakio.mangatube
-- @name Manga Tube
-- @lang de
-- @version 2
-- @nsfw false
-- @baseUrl https://manga-tube.me
-- Native Otakio extension: Manga Tube, the largest German scanlation site (public JSON API).
-- The site first shows a "Verifying the connection" page that a browser passes on its own: its script looks for a
-- number whose SHA-256 with the page's token starts with N zero bits, sends it back, and gets a pass cookie for about
-- a day. Otakio does the same, like keiyoushi's MangaTube does (Apache-2.0). No login, no paid content.

local U = Engines.util
local BASE = "https://manga-tube.me"
local LATEST_PAGE = 40

local band, bor, bxor, bnot = bit.band, bit.bor, bit.bxor, bit.bnot
local rshift, lshift, ror, tobit = bit.rshift, bit.lshift, bit.ror, bit.tobit
local byte, char, rep, find, match = string.byte, string.char, string.rep, string.find, string.match
local sub = string.rawsub or string.sub -- byte-based: utils.lua makes string.sub UTF-8 aware

local p = U.newParser({id = "OTAKIO_MANGATUBE", name = "Manga Tube", baseUrl = BASE, lang = "de", version = 2, engine = "native"}, {})

local function str(v)
	return type(v) == "string" and v ~= "" and v or nil
end

-------------------------------------------------------------------------------
-- The connection check: SHA-256 proof of work, as the site's own challange.js does it
-------------------------------------------------------------------------------

local K = {
	0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
	0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
	0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
	0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
	0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
	0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
	0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
	0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2
}
for i = 1, 64 do
	K[i] = tobit(K[i])
end
local H0 = {0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19}
for i = 1, 8 do
	H0[i] = tobit(H0[i])
end
local W = {}

-- one SHA-256 block (64 bytes of s from byte off+1) on state h; returns the new state in a new table
local function compress(h, s, off)
	for i = 0, 15 do
		local a, b, c, d = byte(s, off + i * 4 + 1, off + i * 4 + 4)
		W[i] = bor(lshift(a, 24), lshift(b, 16), lshift(c, 8), d)
	end
	for i = 16, 63 do
		local x, y = W[i - 15], W[i - 2]
		local s0 = bxor(ror(x, 7), ror(x, 18), rshift(x, 3))
		local s1 = bxor(ror(y, 17), ror(y, 19), rshift(y, 10))
		W[i] = tobit(W[i - 16] + s0 + W[i - 7] + s1)
	end
	local a, b, c, d, e, f, g, hh = h[1], h[2], h[3], h[4], h[5], h[6], h[7], h[8]
	for i = 0, 63 do
		local t1 = hh + bxor(ror(e, 6), ror(e, 11), ror(e, 25)) + bxor(band(e, f), band(bnot(e), g)) + K[i + 1] + W[i]
		local t2 = bxor(ror(a, 2), ror(a, 13), ror(a, 22)) + bxor(band(a, b), band(a, c), band(b, c))
		hh, g, f, e, d, c, b, a = g, f, e, tobit(d + t1), c, b, a, tobit(t1 + t2)
	end
	return {tobit(h[1] + a), tobit(h[2] + b), tobit(h[3] + c), tobit(h[4] + d),
		tobit(h[5] + e), tobit(h[6] + f), tobit(h[7] + g), tobit(h[8] + hh)}
end

-- hex digit -> its value, for the zero-bit check on a hex digest
local HEXVAL = {}
for i = 0, 15 do
	HEXVAL[string.format("%x", i)] = i
end

-- the same search with the engine's SHA-256 in C (engine 2): far faster than the Lua blocks when LuaJIT can't compile
-- (Vita3K runs with the JIT off)
local function proofOfWorkNative(prefix, zeros, limit)
	local sha = HashNative.sha256
	local full = math.floor(zeros / 4)
	local zerosHex = rep("0", full)
	local partLimit = lshift(1, 4 - zeros % 4) -- the next hex digit must be below this
	local co = coroutine.running()
	for nonce = 0, limit do
		local hex = sha(prefix .. nonce)
		if sub(hex, 1, full) == zerosHex and (zeros % 4 == 0 or HEXVAL[sub(hex, full + 1, full + 1)] < partLimit) then
			return nonce
		end
		if co and nonce % 300 == 299 then
			coroutine.yield(false) -- keep the screen moving while it searches
		end
	end
	return nil
end

-- the smallest nonce whose SHA-256(prefix .. nonce) starts with `zeros` zero bits
local function proofOfWork(prefix, zeros)
	if HashNative and HashNative.sha256 then
		return proofOfWorkNative(prefix, zeros, lshift(1, math.min(zeros, 24)) * 32)
	end
	-- the whole 64-byte blocks of the prefix are the same for every nonce: hash them once
	local mid = H0
	local whole = #prefix - #prefix % 64
	for off = 0, whole - 64, 64 do
		mid = compress(mid, prefix, off)
	end
	local rest = sub(prefix, whole + 1)
	local shift = 32 - zeros
	local limit = lshift(1, math.min(zeros, 24)) * 32
	local co = coroutine.running()
	for nonce = 0, limit do
		local n = tostring(nonce)
		local len = #prefix + #n
		local tail = rest .. n .. "\128"
		local pad = (56 - #tail) % 64
		local bits = len * 8
		tail = tail .. rep("\0", pad) .. "\0\0\0\0" .. char(band(rshift(bits, 24), 255), band(rshift(bits, 16), 255),
			band(rshift(bits, 8), 255), band(bits, 255))
		local h = mid
		for off = 0, #tail - 64, 64 do
			h = compress(h, tail, off)
		end
		if rshift(h[1], shift) == 0 then
			return nonce
		end
		if co and nonce % 250 == 249 then
			coroutine.yield(false) -- keep the screen moving while it searches
		end
	end
	return nil
end

local function isCheckPage(body)
	return type(body) == "string" and find(body, "_challange", 1, true) ~= nil
end

-- passes the check of a "Verifying the connection" page; the pass cookie stays in the engine's cookie store
local function passCheck(body)
	local cfg = match(body, "_challange%s*=%s*(%b{})")
	local data = cfg and Json.decode(cfg)
	local tk, d = type(data) == "table" and str(data.tk), type(data) == "table" and tonumber(data.d)
	if not tk or not d or d < 1 or d > 32 then
		Console.error("Manga Tube: unknown connection check")
		return false
	end
	local nonce = proofOfWork(tk .. ":", d)
	if not nonce then
		return false
	end
	Http.post(BASE .. "/", "", {["x-challange-token"] = tk, ["x-challange-nonce"] = tostring(nonce), Referer = BASE .. "/"})
	-- the home page then hands out the session cookies the API wants
	return not isCheckPage(Http.get(BASE .. "/", {Referer = BASE .. "/"}))
end

local ready = false

local function api(path, slug)
	local headers = {Accept = "application/json", Referer = BASE .. (slug and ("/series/" .. slug) or "/")}
	if slug then
		headers["Use-Parameter"] = "manga_slug"
	end
	if not ready then
		-- first call of this run: the session cookies come with the home page
		local home = Http.get(BASE .. "/", {Referer = BASE .. "/"})
		if isCheckPage(home) then
			passCheck(home)
		end
		ready = true
	end
	local body = Http.get(BASE .. path, headers)
	if isCheckPage(body) and passCheck(body) then
		body = Http.get(BASE .. path, headers)
	end
	local data = Json.decode(body, 4000)
	return type(data) == "table" and data or {}
end

-------------------------------------------------------------------------------
-- Lists
-------------------------------------------------------------------------------

local function addAll(dt, list)
	local seen = {}
	for _, m in ipairs(type(list) == "table" and list or {}) do
		if type(m) == "table" and str(m.url) and str(m.title) and not seen[m.url] then
			seen[m.url] = true
			U.addManga(dt, p, m.title, BASE .. m.url, str(m.cover))
		end
	end
end

function p:getPopularManga(page, dt)
	if page == 1 then
		local data = api("/api/home/top-manga")
		addAll(dt, type(data.data) == "table" and data.data.manga)
	end
	dt.NoPages = true
end

function p:getLatestManga(page, dt)
	local offset = (page - 1) * LATEST_PAGE
	local data = api("/api/home/updates?offset=" .. offset)
	local list = {}
	for _, e in ipairs(type(data.data) == "table" and type(data.data.published) == "table" and data.data.published or {}) do
		if type(e) == "table" and type(e.manga) == "table" then
			list[#list + 1] = e.manga
		end
	end
	addAll(dt, list)
	dt.NoPages = offset >= LATEST_PAGE * 2
end

function p:searchManga(query, page, dt)
	if page == 1 then
		local data = api("/api/manga/quick-search?query=" .. Http.encode(Engines.decodeSearch(query)))
		addAll(dt, data.data)
	end
	dt.NoPages = true
end

-------------------------------------------------------------------------------
-- Details, chapters, pages
-------------------------------------------------------------------------------

local function num(v)
	v = tonumber(v) or 0
	return v == math.floor(v) and tostring(math.floor(v)) or tostring(v)
end

local function names(list)
	local out = {}
	for _, x in ipairs(type(list) == "table" and list or {}) do
		if type(x) == "table" and str(x.name) then
			out[#out + 1] = x.name
		end
	end
	return table.concat(out, ", ")
end

local STATUS = {[1] = "Laufend", [2] = "Abgeschlossen"}

function p:getChapters(manga, dt)
	local slug = match(manga.Link or "", "/series/([^/?#]+)")
	if not slug then
		return
	end
	local info = api("/api/manga/" .. slug, slug)
	local m = type(info.data) == "table" and type(info.data.manga) == "table" and info.data.manga or {}
	dt.Description = Engines.buildInfo({Author = names(m.author), Artist = names(m.artist), Status = STATUS[tonumber(m.status)]},
		str(m.description) or "")
	if str(m.cover) then
		manga.NewImageLink = Http.image(m.cover, BASE .. "/")
	end
	local data = api("/api/manga/" .. slug .. "/chapters", slug)
	local chapters = type(data.data) == "table" and type(data.data.chapters) == "table" and data.data.chapters or {}
	-- the API lists the newest chapter first; Otakio stores them oldest first
	for i = #chapters, 1, -1 do
		local c = chapters[i]
		if type(c) == "table" and c.id then
			local name = ""
			if (tonumber(c.volume) or 0) > 0 then
				name = "Vol. " .. num(c.volume) .. " "
			end
			name = name .. "Ch. " .. num(c.number)
			if (tonumber(c.subNumber) or 0) > 0 then
				name = name .. "." .. num(c.subNumber)
			end
			if str(c.name) then
				name = name .. " - " .. c.name
			end
			dt[#dt + 1] = {Name = name, Link = "/api/manga/" .. slug .. "/chapter/" .. tostring(c.id),
				Date = str(c.publishedAt) and sub(c.publishedAt, 1, 10) or nil, Pages = {}, Manga = manga}
		end
	end
end

function p:prepareChapter(chapter, dt)
	local slug = match(chapter.Link or "", "/api/manga/([^/]+)/chapter/")
	if not slug then
		return
	end
	local data = api(chapter.Link, slug)
	local ch = type(data.data) == "table" and type(data.data.chapter) == "table" and data.data.chapter or {}
	local pages = {}
	for _, pg in ipairs(type(ch.pages) == "table" and ch.pages or {}) do
		if type(pg) == "table" then
			local url = str(pg.url) or str(pg.alt_source)
			if url then
				pages[#pages + 1] = {n = tonumber(pg.page) or #pages + 1, url = url}
			end
		end
	end
	table.sort(pages, function(a, b) return a.n < b.n end)
	for _, pg in ipairs(pages) do
		dt[#dt + 1] = pg.url
	end
end

function p:loadChapterPage(link, dt)
	dt.Link = Http.image(link, BASE .. "/")
end
