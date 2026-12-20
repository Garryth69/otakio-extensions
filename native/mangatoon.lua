-- @id otakio.mangatoon
-- @name MangaToon
-- @lang all
-- @langs en,pt-BR,es,id,fr,zh,vi,th
-- @version 1
-- @nsfw false
-- @baseUrl https://mangatoon.mobi
-- Native Otakio extension: MangaToon, a multi-language webcomic platform (free episodes only). Lists come from the
-- website; episodes and pages come from the API of its mobile site, signed with MD5 like that site's own script does,
-- as in keiyoushi's MangaToon (Apache-2.0). Pages use the plain JPEG copy the site's reader loads.

local U = Engines.util
local API = "https://sg.mangatoon.mobi"
local H5 = "https://h5.mangatoon.mobi"
local SIGN_KEY = "66c10a61bd916c23f3b33810d3785d17"

local band, bor, bxor, bnot = bit.band, bit.bor, bit.bxor, bit.bnot
local lshift, rshift, rol, tobit = bit.lshift, bit.rshift, bit.rol, bit.tobit
local byte, char, rep, find, match, gsub, format = string.byte, string.char, string.rep, string.find, string.match,
	string.gsub, string.format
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
-- Sources
-------------------------------------------------------------------------------

-- the API's "_" is a time stamp the server does not check (extensions have no clock)
local STAMP = "1797186773"

local function poster(url)
	url = str(url)
	if not url then
		return nil
	end
	url = gsub(url, "^http://", "https://")
	return (gsub(url, "(%.%a+)%-poster[%w]*$", "%1"))
end

local function page(url)
	url = gsub(url, "/encrypted/", "/watermark/")
	url = gsub(url, "%.webp$", ".jpg")
	url = gsub(url, "%.e%.pic%.", "-e-pic.")
	url = gsub(url, "%.c%.pic%.", "-c-pic.")
	return (gsub(url, "^http://", "https://"))
end

local function build(lang, urlLang, web, name, id)
	local p = U.newParser({id = id, name = name, baseUrl = web, lang = lang, version = 1, engine = "native"}, {})

	local function api(path, contentId)
		local q = "_=" .. STAMP .. "&_language=" .. urlLang .. "&_platform=web&_preference=girl&_v=3.07.00&_webp=false&id=" ..
			contentId
		local sign = md5hex(path .. q .. SIGN_KEY)
		local data = Json.decode(Http.get(API .. path .. "?sign=" .. sign .. "&" .. q, {Accept = "application/json",
			Referer = H5 .. "/"}) or "", 4000)
		return type(data) == "table" and data.data or nil
	end

	local function list(dt, url, full)
		local doc = Http.getDocument(url, {Referer = web .. "/"})
		local n = 0
		for _, a in ipairs(doc:select("div.genre-content div.items a")) do
			local t = a:selectFirst("div.content-title")
			local img = a:selectFirst("img")
			if t then
				local src = img and (img:attr("abs:data-src") ~= "" and img:attr("abs:data-src") or img:attr("abs:src")) or nil
				U.addManga(dt, p, U.trim(t:text()), a:attr("abs:href"), poster(src))
				n = n + 1
			end
		end
		if full then
			dt.NoPages = n < 18
		else
			dt.NoPages = doc:selectFirst("span.next") == nil
		end
	end

	local function pageArg(pg)
		return pg > 1 and ("?page=" .. (pg - 1)) or ""
	end

	function p:getPopularManga(pg, dt)
		list(dt, web .. "/genre/" .. (lang == "pt-BR" and "comic" or "hot") .. pageArg(pg))
	end

	function p:getLatestManga(pg, dt)
		list(dt, web .. "/genre/new" .. pageArg(pg), true)
	end

	function p:searchManga(query, pg, dt)
		local doc = Http.getDocument(web .. "/search?word=" .. Http.encode(U.trim(Engines.decodeSearch(query))),
			{Referer = web .. "/"})
		for _, item in ipairs(doc:select("div.comics-result div.recommend-item")) do
			local a = item:selectFirst("a")
			local t = item:selectFirst("div.recommend-comics-title")
			local img = item:selectFirst("img")
			if a and t and find(a:attr("abs:href"), "mangatoon", 1, true) then
				local src = img and (img:attr("abs:data-src") ~= "" and img:attr("abs:data-src") or img:attr("abs:src")) or nil
				U.addManga(dt, p, U.trim(t:text()), a:attr("abs:href"), poster(src))
			end
		end
		dt.NoPages = true
	end

	local function contentId(link)
		return match(link or "", "content_id=(%d+)") or match(link or "", "/detail/(%d+)") or
			match(link or "", "/watch/(%d+)/") or match(link or "", "/(%d+)%-[^/]*$") or
			match(link or "", "^https?://[^/]+/(%d+)")
	end

	function p:getChapters(manga, dt)
		local cid = contentId(manga.Link)
		if not cid then
			return
		end
		local d = api("/api/content/detail", cid)
		if type(d) == "table" then
			local tags = {}
			for _, t in ipairs(type(d.tags) == "table" and d.tags or {}) do
				if type(t) == "table" and str(t.name) then
					tags[#tags + 1] = t.name
				end
			end
			dt.Description = Engines.buildInfo({Author = type(d.author) == "table" and str(d.author.name) or nil,
				Status = d.is_end == true and "Completed" or "Ongoing", Genres = tags}, str(d.content_description) or "")
			if poster(d.image_url) then
				manga.NewImageLink = Http.image(poster(d.image_url), web .. "/")
			end
		end
		-- the API lists episodes oldest first, as Otakio stores them; paid episodes are left out
		local eps = api("/api/content/episodes", cid)
		for i, e in ipairs(type(eps) == "table" and eps or {}) do
			if type(e) == "table" and e.id and e.is_fee ~= true then
				dt[#dt + 1] = {Name = str(e.title) or ("#" .. tostring(e.weight)), Link = web .. "/watch/" .. cid .. "/" ..
					tostring(e.id), Pages = {}, Manga = manga}
			end
			if i % 300 == 0 then
				coroutine.yield(false)
			end
		end
	end

	function p:prepareChapter(chapter, dt)
		local eid = match(chapter.Link or "", "/watch/%d+/(%d+)")
		if not eid then
			return
		end
		local pics = api("/api/cartoons/pictures", eid)
		for _, pic in ipairs(type(pics) == "table" and pics or {}) do
			if type(pic) == "table" and str(pic.url) then
				dt[#dt + 1] = page(pic.url)
			end
		end
	end

	function p:loadChapterPage(link, dt)
		dt.Link = Http.image(link, H5 .. "/")
	end

	return p
end

build("en", "en", "https://mangatoon.mobi/en", "MangaToon", "OTAKIO_MANGATOON_EN")
build("pt-BR", "pt", "https://mangatoon.mobi/pt", "MangaToon (PT-BR)", "OTAKIO_MANGATOON_PTBR")
build("es", "es", "https://mangatoon.mobi/es", "MangaToon (ES)", "OTAKIO_MANGATOON_ES")
build("id", "id", "https://mangatoon.mobi/id", "MangaToon (ID)", "OTAKIO_MANGATOON_ID")
build("fr", "fr", "https://fr.mangatoon.mobi", "MangaToon (FR)", "OTAKIO_MANGATOON_FR")
build("zh", "cn", "https://mangatoon.mobi/cn", "MangaToon (ZH)", "OTAKIO_MANGATOON_ZH")
build("vi", "vi", "https://mangatooncom.vn/vi", "MangaToon (VI)", "OTAKIO_MANGATOON_VI")
build("th", "th", "https://mangatoon.mobi/th", "MangaToon (TH)", "OTAKIO_MANGATOON_TH")
