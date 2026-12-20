-- @id otakio.mangataro
-- @name MangaTaro
-- @lang en
-- @version 1
-- @nsfw false
-- @baseUrl https://mangataro.org
-- Native Otakio extension: MangaTaro and Rolia Scan (the same WordPress reader). Their reader signs each chapter-list
-- request with an MD5 token built from the current server time; Otakio builds the same token, like keiyoushi's
-- MangaTaro theme (Apache-2.0). The server time comes from the site's own /cdn-cgi/trace (only its "ts=" line is read).

local U = Engines.util

local band, bor, bxor, bnot = bit.band, bit.bor, bit.bxor, bit.bnot
local lshift, rshift, rol, tobit = bit.lshift, bit.rshift, bit.rol, bit.tobit
local byte, char, rep, find, match, gsub, format = string.byte, string.char, string.rep, string.find, string.match,
	string.gsub, string.format
local sub = string.rawsub or string.sub -- byte-based: utils.lua makes string.sub UTF-8 aware
local concat, floor = table.concat, math.floor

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
-- Time
-------------------------------------------------------------------------------

-- UTC "yyyyMMddHH" and "yyyy-MM-dd" for a Unix time (days-from-civil, inverted)
local function utcParts(ts)
	local days = floor(ts / 86400)
	local hour = floor((ts % 86400) / 3600)
	local z = days + 719468
	local era = floor(z / 146097)
	local doe = z - era * 146097
	local yoe = floor((doe - floor(doe / 1460) + floor(doe / 36524) - floor(doe / 146096)) / 365)
	local y = yoe + era * 400
	local doy = doe - (365 * yoe + floor(yoe / 4) - floor(yoe / 100))
	local mp = floor((5 * doy + 2) / 153)
	local d = doy - floor((153 * mp + 2) / 5) + 1
	local m = mp < 10 and mp + 3 or mp - 9
	if m <= 2 then
		y = y + 1
	end
	return y, m, d, hour
end

local UNIT = {second = 1, minute = 60, hour = 3600, day = 86400, week = 604800, month = 2592000, year = 31536000}

-------------------------------------------------------------------------------
-- Sources
-------------------------------------------------------------------------------

local function build(name, id, base, browsePages)
	local p = U.newParser({id = id, name = name, baseUrl = base, lang = "en", version = 1, engine = "native"}, {})
	local headers = {Accept = "application/json", Referer = base .. "/", ["X-Requested-With"] = "XMLHttpRequest"}

	local function serverTime()
		local body = Http.get(base .. "/cdn-cgi/trace", {Referer = base .. "/"})
		return tonumber(match(body or "", "\nts=(%d+)")) or tonumber(match(body or "", "^ts=(%d+)"))
	end

	local function browse(dt, page, query, sort)
		local seen = {}
		local first = (page - 1) * browsePages + 1
		local last
		for apiPage = first, first + browsePages - 1 do
			local body = Http.request({url = base .. "/wp-json/manga/v1/load", method = "POST", contentType = "json",
				body = Json.encode({page = apiPage, search = query, years = "[]", genres = "[]", types = "[]", statuses = "[]",
					sort = sort, genreMatchMode = "any"}), headers = headers})
			local data = Json.decode(body or "", 4000)
			data = type(data) == "table" and data or {}
			last = #data
			for _, m in ipairs(data) do
				if type(m) == "table" and m.type ~= "Novel" and str(m.url) and str(m.title) and m.id and not seen[m.id] then
					seen[m.id] = true
					local slug = match(m.url, "/manga/([^/?#]+)") or match(m.url, "/read/([^/?#]+)")
					if slug then
						U.addManga(dt, p, U.trim(Html.unescape and Html.unescape(m.title) or m.title),
							base .. "/manga/" .. slug .. "#" .. tostring(m.id), str(m.cover))
					end
				end
			end
			if last < 24 then
				break
			end
		end
		dt.NoPages = last < 24
	end

	function p:getPopularManga(page, dt)
		browse(dt, page, "", "popular_desc")
	end

	function p:getLatestManga(page, dt)
		browse(dt, page, "", "post_desc")
	end

	function p:searchManga(query, page, dt)
		browse(dt, page, U.trim(Engines.decodeSearch(query)), "popular_desc")
	end

	local function terms(m, taxonomy)
		local out = {}
		local emb = type(m._embedded) == "table" and m._embedded["wp:term"]
		for _, group in ipairs(type(emb) == "table" and emb or {}) do
			if type(group) == "table" and type(group[1]) == "table" and group[1].taxonomy == taxonomy then
				for _, t in ipairs(group) do
					if type(t) == "table" and str(t.name) then
						out[#out + 1] = t.name
					end
				end
			end
		end
		return out
	end

	function p:getChapters(manga, dt)
		local mangaId = match(manga.Link or "", "#(%d+)$")
		if not mangaId then
			return
		end
		local info = Json.decode(Http.get(base .. "/wp-json/wp/v2/manga/" .. mangaId .. "?_embed", headers) or "", 4000)
		if type(info) == "table" then
			local content = type(info.content) == "table" and str(info.content.rendered)
			local desc = content and U.trim(Html.parse(content, base .. "/"):text()) or ""
			dt.Description = Engines.buildInfo({Author = concat(terms(info, "manga_author"), ", "),
				Genres = terms(info, "post_tag")}, desc)
			local media = type(info._embedded) == "table" and info._embedded["wp:featuredmedia"]
			if type(media) == "table" and type(media[1]) == "table" and str(media[1].source_url) then
				manga.NewImageLink = Http.image(media[1].source_url, base .. "/")
			end
		end

		local now = serverTime()
		if not now then
			return
		end
		local y, mo, d, h = utcParts(now)
		local token = sub(md5hex(now .. "mng_ch_" .. format("%04d%02d%02d%02d", y, mo, d, h)), 1, 16)
		local all = {}
		local offset = 0
		repeat
			local url = base .. "/auth/manga-chapters?manga_id=" .. mangaId .. "&offset=" .. offset ..
				"&limit=500&order=DESC&_t=" .. token .. "&_ts=" .. now
			local data = Json.decode(Http.get(url, headers) or "", 4000)
			local list = type(data) == "table" and type(data.chapters) == "table" and data.chapters or {}
			for _, c in ipairs(list) do
				all[#all + 1] = c
			end
			offset = #all
		until #list == 0 or not (type(data) == "table" and data.has_more == true) or offset > 20000

		-- the API lists the newest chapter first; Otakio stores them oldest first
		for i = #all, 1, -1 do
			local c = all[i]
			if type(c) == "table" and str(c.url) and (c.language == nil or string.lower(tostring(c.language)) == "en") then
				local chName = "Chapter " .. tostring(c.chapter or "")
				local title = str(c.title)
				if title and title ~= "N/A" and title ~= "—" then
					chName = chName .. ": " .. title
				end
				local date
				local amount, unit = match(str(c.date) or "", "(%d+)%s+(%a-)s?%s+ago")
				if amount and UNIT[unit] then
					local cy, cm, cd = utcParts(now - tonumber(amount) * UNIT[unit])
					date = format("%04d-%02d-%02d", cy, cm, cd)
				end
				dt[#dt + 1] = {Name = chName, Link = gsub(c.url, "/$", ""), Date = date, Pages = {}, Manga = manga}
			end
			if i % 300 == 0 then
				coroutine.yield(false)
			end
		end
	end

	function p:prepareChapter(chapter, dt)
		local chapterId = match(chapter.Link or "", "%-(%d+)$") or match(chapter.Link or "", "/(%d+)$")
		if not chapterId then
			return
		end
		local data = Json.decode(Http.get(base .. "/auth/chapter-content?chapter_id=" .. chapterId, headers) or "", 2000)
		for _, img in ipairs(type(data) == "table" and type(data.images) == "table" and data.images or {}) do
			if str(img) then
				dt[#dt + 1] = img
			end
		end
	end

	function p:loadChapterPage(link, dt)
		dt.Link = Http.image(link, base .. "/")
	end

	return p
end

build("MangaTaro", "OTAKIO_MANGATARO", "https://mangataro.org", 1)
build("Rolia Scan", "OTAKIO_ROLIASCAN", "https://roliascan.com", 3)
