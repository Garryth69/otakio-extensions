-- @id otakio.mangeek
-- @name ManGeek
-- @lang pt-BR
-- @version 1
-- @nsfw false
-- @baseUrl https://mangeek.app
-- Native Otakio extension: ManGeek, a Brazilian manga app/site. Its API signs each call with an MD5 key over the
-- route input (or a hex time nonce), like keiyoushi's ManGeek (Apache-2.0). The API only refuses nonces older than
-- about a day, and extensions have no clock, so Otakio sends a fixed nonce that never gets old.

local U = Engines.util
local BASE = "https://mangeek.app"
local API = "http://geekstations.com.br/api/v2/pt"
local NONCE = "3B9ACA00000" -- a time far in the future (hex milliseconds), accepted like the reader's own

local band, bor, bxor, bnot = bit.band, bit.bor, bit.bxor, bit.bnot
local lshift, rshift, rol, tobit = bit.lshift, bit.rshift, bit.rol, bit.tobit
local byte, char, rep, find, match, gsub, format = string.byte, string.char, string.rep, string.find, string.match,
	string.gsub, string.format
local concat, floor = table.concat, math.floor

local p = U.newParser({id = "OTAKIO_MANGEEK", name = "ManGeek", baseUrl = BASE, lang = "pt-BR", version = 1,
	engine = "native"}, {})

local function str(v)
	return type(v) == "string" and v ~= "" and v or nil
end

-------------------------------------------------------------------------------
-- MD5
-------------------------------------------------------------------------------

local MD5_K, MD5_S = {}, {
	7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
	5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
	4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
	6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21
}
for i = 0, 63 do
	MD5_K[i] = tobit(floor(math.abs(math.sin(i + 1)) * 4294967296))
end

local function md5hex(msg)
	local len = #msg
	msg = msg .. "\128" .. rep("\0", (55 - len) % 64)
	local bits = len * 8
	for i = 0, 7 do
		msg = msg .. char(floor(bits / 2 ^ (8 * i)) % 256)
	end
	local a0, b0, c0, d0 = tobit(0x67452301), tobit(0xefcdab89), tobit(0x98badcfe), tobit(0x10325476)
	local M = {}
	for off = 1, #msg, 64 do
		for i = 0, 15 do
			local b1, b2, b3, b4 = byte(msg, off + i * 4, off + i * 4 + 3)
			M[i] = bor(b1, lshift(b2, 8), lshift(b3, 16), lshift(b4, 24))
		end
		local a, b, c, d = a0, b0, c0, d0
		for i = 0, 63 do
			local f, g
			if i < 16 then
				f, g = bor(band(b, c), band(bnot(b), d)), i
			elseif i < 32 then
				f, g = bor(band(d, b), band(bnot(d), c)), (5 * i + 1) % 16
			elseif i < 48 then
				f, g = bxor(b, c, d), (3 * i + 5) % 16
			else
				f, g = bxor(c, bor(b, bnot(d))), (7 * i) % 16
			end
			f = tobit(f + a + MD5_K[i] + M[g])
			a, d, c = d, c, b
			b = tobit(b + rol(f, MD5_S[i + 1]))
		end
		a0, b0, c0, d0 = tobit(a0 + a), tobit(b0 + b), tobit(c0 + c), tobit(d0 + d)
	end
	local out = {}
	for _, v in ipairs({a0, b0, c0, d0}) do
		for i = 0, 3 do
			out[#out + 1] = format("%02x", band(rshift(v, 8 * i), 0xff))
		end
	end
	return concat(out)
end

-------------------------------------------------------------------------------
-- API
-------------------------------------------------------------------------------

local function signed(route, input)
	local key = md5hex("M<" .. (input or NONCE) .. "#MANG33K>D")
	return API .. "/" .. route .. "/" .. NONCE .. "/" .. (input and (input .. "/") or "") .. key
end

local function call(url, body)
	local raw
	if body then
		raw = Http.request({url = url, method = "POST", body = body, contentType = "json",
			headers = {Accept = "application/json", Referer = BASE .. "/"}})
	else
		raw = Http.get(url, {Accept = "application/json", Referer = BASE .. "/"})
	end
	local data = Json.decode(raw or "", 4000)
	return type(data) == "table" and data or {}
end

local function image(url)
	url = str(url)
	if not url then
		return nil
	end
	return (gsub(url, "^https?://51%.79%.78%.152", "https://static.geekstations.com.br"))
end

local function addAll(dt, list, seen)
	for _, m in ipairs(type(list) == "table" and list or {}) do
		if type(m) == "table" and m.id and str(m.title) and not seen[m.id] then
			seen[m.id] = true
			U.addManga(dt, p, m.title, BASE .. "/manga/" .. tostring(m.id), image(m.thumbnail))
		end
	end
end

local function mangasOf(list)
	local out = {}
	for _, n in ipairs(type(list) == "table" and list or {}) do
		if type(n) == "table" and type(n.manga) == "table" then
			out[#out + 1] = n.manga
		end
	end
	return out
end

function p:getPopularManga(page, dt)
	local h = call(signed("home"))
	local seen = {}
	addAll(dt, h.tops, seen)
	addAll(dt, h.trending, seen)
	addAll(dt, mangasOf(h.news), seen)
	addAll(dt, mangasOf(h.reading), seen)
	for _, c in ipairs(type(h.categories) == "table" and h.categories or {}) do
		if type(c) == "table" then
			addAll(dt, c.list, seen)
		end
	end
	dt.NoPages = true
end

function p:getLatestManga(page, dt)
	local h = call(signed("home"))
	addAll(dt, mangasOf(h.news), {})
	dt.NoPages = true
end

function p:searchManga(query, page, dt)
	query = string.lower(U.trim(Engines.decodeSearch(query)))
	if query ~= "" then
		addAll(dt, call(signed("search", Http.encode(query)), '{"tags":[]}'), {})
	end
	dt.NoPages = true
end

function p:getChapters(manga, dt)
	local id = match(manga.Link or "", "/manga/(%d+)")
	if not id then
		return
	end
	local m = call(signed("manga", id))
	local desc = str(m.description) or ""
	if str(m.alternative_title) and string.lower(m.alternative_title) ~= string.lower(m.title or "") then
		desc = "Título alternativo: " .. m.alternative_title .. (desc ~= "" and ("\n\n" .. desc) or "")
	end
	local status = m.finished == true and "Completo" or m.finished == false and "Em lançamento" or nil
	dt.Description = Engines.buildInfo({Status = status, Genres = type(m.tags) == "table" and m.tags or {}}, desc)
	if image(m.thumbnail) then
		manga.NewImageLink = Http.image(image(m.thumbnail), BASE .. "/")
	end
	-- the API lists the oldest chapter first, as Otakio stores them
	for _, c in ipairs(type(m.chapters) == "table" and m.chapters or {}) do
		if type(c) == "table" and c.id then
			dt[#dt + 1] = {Name = str(c.title) or ("#" .. tostring(c.id)), Link = BASE .. "/chapter/" .. tostring(c.id),
				Pages = {}, Manga = manga}
		end
	end
end

function p:prepareChapter(chapter, dt)
	local id = match(chapter.Link or "", "/chapter/(%d+)")
	if not id then
		return
	end
	for _, route in ipairs({"chapter", "mirror"}) do
		local data = call(signed(route, id))
		for _, url in ipairs(type(data.pages) == "table" and data.pages or {}) do
			if image(url) then
				dt[#dt + 1] = image(url)
			end
		end
		if #dt > 0 then
			return
		end
	end
end

function p:loadChapterPage(link, dt)
	dt.Link = Http.image(link, BASE .. "/")
end
