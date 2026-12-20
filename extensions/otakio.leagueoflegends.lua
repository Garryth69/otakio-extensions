-- @id otakio.leagueoflegends
-- @name League of Legends
-- @lang all
-- @langs en,de,es,es-419,fr,it,pl,el,ro,hu,cs,pt-BR,ja,ru,tr,ko
-- @version 1
-- @nsfw false
-- @baseUrl https://universe.leagueoflegends.com
-- Native Otakio extension: the official free League of Legends comics (Riot Games Universe site), in 16 languages.
-- Public JSON API. Adapted from keiyoushi's LOLUniverse (Apache-2.0).

local U = Engines.util
local BASE = "https://universe.leagueoflegends.com"
local MEEPS = "https://universe-meeps.leagueoflegends.com/v1"
local COMICS = "https://universe-comics.leagueoflegends.com/comics"

local function str(v)
	return type(v) == "string" and v ~= "" and v or nil
end

local function getJson(url)
	local data = Json.decode(Http.get(url, {Origin = BASE, Referer = BASE .. "/", Accept = "application/json"}), 4000)
	return type(data) == "table" and data or nil
end

local function uri(img)
	return type(img) == "table" and str(img.uri) or nil
end

local function clean(html)
	html = string.gsub(html or "", "</p>%s*", "\n")
	return U.trim((string.gsub(html, "<[^>]+>", "")))
end

local function build(lang, locale, name, id)
	local p = U.newParser({id = id, name = name, baseUrl = BASE, lang = lang, version = 1, engine = "native"}, {})

	-- a comic's url is /<locale>/comic/<series> (a series) or /<locale>/comic/<series>/<issue> (a one-shot)
	local function list(dt, query)
		local hub = getJson(MEEPS .. "/" .. locale .. "/comics/index.json")
		local sections = hub and type(hub.sections) == "table" and hub.sections or {}
		local q = query and query ~= "" and string.lower(query) or nil
		for _, key in ipairs({"series", "one-shots"}) do
			local section = type(sections[key]) == "table" and sections[key].data or {}
			for _, c in ipairs(type(section) == "table" and section or {}) do
				local title, url = str(c.title), str(c.url)
				local hay = string.lower((title or "") .. " " .. (str(c.subtitle) or ""))
				if title and url and (not q or string.find(hay, q, 1, true)) then
					U.addManga(dt, p, title, BASE .. url, uri(c.background))
				end
			end
		end
	end

	function p:getPopularManga(page, dt)
		if page == 1 then
			list(dt)
		end
		dt.NoPages = true
	end

	p.getLatestManga = p.getPopularManga

	function p:searchManga(query, page, dt)
		if page == 1 then
			list(dt, Engines.decodeSearch(query))
		end
		dt.NoPages = true
	end

	function p:getChapters(manga, dt)
		local path = string.match(manga.Link or "", "/comic/([^?#]+)")
		if not path then
			return
		end
		path = string.gsub(path, "/$", "")
		if string.find(path, "/", 1, true) then
			-- a one-shot is its own only chapter
			dt[#dt + 1] = {Name = "One Shot", Link = path, Pages = {}, Manga = manga}
			return
		end
		local series = getJson(MEEPS .. "/" .. locale .. "/comics/" .. path .. "/index.json")
		if not series then
			return
		end
		dt.Description = clean(str(series.description))
		local issues = type(series.issues) == "table" and series.issues or {}
		for _, issue in ipairs(issues) do
			local link = str(issue.url) and string.match(issue.url, "/comic/([^?#]+)")
			if link then
				local n = tonumber(issue.index)
				local title = str(issue.title) or link
				dt[#dt + 1] = {Name = (n and (math.floor(n) .. ". ") or "") .. title, Link = link, Pages = {}, Manga = manga}
			end
		end
		-- the site lists the issues oldest first; keep that order even if it changes
		table.sort(dt, function(a, b)
			local x = tonumber(string.match(a.Name, "^(%d+)%.")) or 0
			local y = tonumber(string.match(b.Name, "^(%d+)%.")) or 0
			return x < y
		end)
	end

	function p:prepareChapter(chapter, dt)
		local data = getJson(COMICS .. "/" .. locale .. "/" .. chapter.Link .. "/index.json")
		local pages = data and type(data["desktop-pages"]) == "table" and data["desktop-pages"] or {}
		for _, row in ipairs(pages) do
			for _, img in ipairs(type(row) == "table" and row or {}) do
				local u = uri(img)
				if u then
					dt[#dt + 1] = u
				end
			end
		end
	end

	function p:loadChapterPage(link, dt)
		dt.Link = Http.image(link, BASE .. "/")
	end
	return p
end

build("en", "en_us", "League of Legends", "OTAKIO_LOL_EN")
build("de", "de_de", "League of Legends (DE)", "OTAKIO_LOL_DE")
build("es", "es_es", "League of Legends (ES)", "OTAKIO_LOL_ES")
build("es-419", "es_mx", "League of Legends (ES-419)", "OTAKIO_LOL_ES419")
build("fr", "fr_fr", "League of Legends (FR)", "OTAKIO_LOL_FR")
build("it", "it_it", "League of Legends (IT)", "OTAKIO_LOL_IT")
build("pl", "pl_pl", "League of Legends (PL)", "OTAKIO_LOL_PL")
build("el", "el_gr", "League of Legends (EL)", "OTAKIO_LOL_EL")
build("ro", "ro_ro", "League of Legends (RO)", "OTAKIO_LOL_RO")
build("hu", "hu_hu", "League of Legends (HU)", "OTAKIO_LOL_HU")
build("cs", "cs_cz", "League of Legends (CS)", "OTAKIO_LOL_CS")
build("pt-BR", "pt_br", "League of Legends (PT-BR)", "OTAKIO_LOL_PTBR")
build("ja", "ja_jp", "League of Legends (JA)", "OTAKIO_LOL_JA")
build("ru", "ru_ru", "League of Legends (RU)", "OTAKIO_LOL_RU")
build("tr", "tr_tr", "League of Legends (TR)", "OTAKIO_LOL_TR")
build("ko", "ko_kr", "League of Legends (KO)", "OTAKIO_LOL_KO")
