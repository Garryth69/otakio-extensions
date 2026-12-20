-- @id otakio.globalcomix
-- @name GlobalComix
-- @lang all
-- @langs sq,ar,bg,bn,pt-BR,zh-Hans,cs,de,da,el,en,es,fa,fi,fil,fr,hi,hu,id,it,he,ja,ko,ms,nl,pl,pt,ro,ru,sv,sl,ta,th,tr,uk,ur,vi
-- @version 1
-- @nsfw true
-- @baseUrl https://globalcomix.com
-- Native Otakio extension: GlobalComix, a comics platform for independent and published creators, in 37 languages.
-- Public JSON API (the web site's own client id). Chapters for paying members only are left out.
-- Adapted from keiyoushi's GlobalComix (Apache-2.0).

local U = Engines.util
local BASE = "https://globalcomix.com"
local API = "https://api.globalcomix.com/v1"
local CLIENT = "gck_d0f170d5729446dcb3b55e6b3ebc7bf6"

local function str(v)
	return type(v) == "string" and v ~= "" and v or nil
end

local function payload(url)
	local body = Http.get(url, {["x-gc-client"] = CLIENT, ["x-gc-identmode"] = "cookie", Referer = BASE .. "/", Accept = "application/json"})
	local data = Json.decode(body, 4000)
	return type(data) == "table" and type(data.payload) == "table" and data.payload or nil
end

-- lang: the ISO code Otakio files the source under; site: GlobalComix's own code for it
local function build(lang, site)
	local name = lang == "en" and "GlobalComix" or ("GlobalComix (" .. string.upper(lang) .. ")")
	local id = "OTAKIO_GLOBALCOMIX_" .. string.upper((string.gsub(lang, "%-", "")))
	local p = U.newParser({id = id, name = name, baseUrl = BASE, lang = lang, version = 1, engine = "native"}, {})

	local function list(page, dt, sort, query)
		local url = API .. "/comics?lang_id%5B%5D=" .. site .. "&p=" .. page
		if sort then
			url = url .. "&sort=" .. sort
		end
		if query and query ~= "" then
			url = url .. "&q=" .. Http.encode(query)
		end
		local data = payload(url)
		for _, c in ipairs(data and type(data.results) == "table" and data.results or {}) do
			if c.id and str(c.name) then
				U.addManga(dt, p, c.name, BASE .. "/c/" .. tostring(c.id), str(c.image_url))
			end
		end
		local pg = data and type(data.pagination) == "table" and data.pagination or {}
		dt.NoPages = not (tonumber(pg.page) and tonumber(pg.total_pages) and tonumber(pg.page) < tonumber(pg.total_pages))
	end

	function p:getPopularManga(page, dt)
		list(page, dt)
	end

	function p:getLatestManga(page, dt)
		list(page, dt, "recent")
	end

	function p:searchManga(query, page, dt)
		list(page, dt, "relevance", Engines.decodeSearch(query))
	end

	function p:getChapters(manga, dt)
		local cid = string.match(manga.Link or "", "/c/(%d+)")
		if not cid then
			return
		end
		local data = payload(API .. "/comics/" .. cid .. "/releases?lang_id=" .. site .. "&all=true")
		local releases = data and type(data.results) == "table" and data.results or {}
		-- the API lists them oldest first, like Otakio stores them
		for _, r in ipairs(releases) do
			if str(r.key) and tonumber(r.premium_only) ~= 1 then
				local label = {}
				if str(r.chapter) then
					label[#label + 1] = "Ch." .. r.chapter
				end
				if str(r.title) then
					label[#label + 1] = r.title
				end
				dt[#dt + 1] = {Name = #label > 0 and table.concat(label, " - ") or r.key, Link = r.key,
					Date = str(r.published_time) and string.sub(r.published_time, 1, 10) or nil, Pages = {}, Manga = manga}
			end
		end
	end

	function p:prepareChapter(chapter, dt)
		local data = payload(API .. "/readV2/" .. chapter.Link)
		local release = data and type(data.results) == "table" and data.results or {}
		for _, pg in ipairs(type(release.page_objects) == "table" and release.page_objects or {}) do
			-- the mobile images are smaller: lighter for the Vita
			local u = str(pg.mobile_image_url) or str(pg.desktop_image_url)
			if u and pg.is_page_paid ~= true then
				dt[#dt + 1] = u
			end
		end
	end

	function p:loadChapterPage(link, dt)
		dt.Link = Http.image(link, BASE .. "/")
	end
	return p
end

build("sq", "al")
build("ar", "ar")
build("bg", "bg")
build("bn", "bn")
build("pt-BR", "br")
build("zh-Hans", "cn")
build("cs", "cz")
build("de", "de")
build("da", "dk")
build("el", "el")
build("en", "en")
build("es", "es")
build("fa", "fa")
build("fi", "fi")
build("fil", "fo")
build("fr", "fr")
build("hi", "hi")
build("hu", "hu")
build("id", "id")
build("it", "it")
build("he", "iw")
build("ja", "jp")
build("ko", "kr")
build("ms", "my")
build("nl", "nl")
build("pl", "pl")
build("pt", "pt")
build("ro", "ro")
build("ru", "ru")
build("sv", "se")
build("sl", "sl")
build("ta", "ta")
build("th", "th")
build("tr", "tr")
build("uk", "ua")
build("ur", "ur")
build("vi", "vi")
