-- @id otakio.mangaclub
-- @name Manga Club
-- @lang all
-- @langs ar,de,en,es,fr,id,pt-BR,ru
-- @version 1
-- @nsfw false
-- @baseUrl https://www.mangaclub.net
-- Native Otakio extension: Manga Club, a multi-language manga site on the Mangaverse WordPress theme.
-- Adapted from keiyoushi's Mangaverse theme (Apache-2.0).

local BASE = "https://www.mangaclub.net"

local U = Engines.util

local function str(v)
	return type(v) == "string" and v ~= "" and v or nil
end

-- covers in their original size, without WordPress's resized suffix (-464x722)
local function original(url)
	return url and (string.gsub(url, "%-%d+x%d+(%.%w+)$", "%1")) or nil
end

-- lang: the ISO code Otakio files the source under; site: the site's language folder
local function build(lang, site, name, id)
	local p = U.newParser({id = id, name = name, baseUrl = BASE, lang = lang, version = 1, engine = "native"}, {})
	local home = BASE .. "/" .. site .. "/"
	local nonce -- the theme's "load more" token, from the last page loaded

	local function H(referer)
		return {Referer = referer or home}
	end

	local function readNonce(body)
		local cfg = string.match(body or "", "var mangaverse_ajax%s*=%s*(%b{})")
		local data = cfg and Json.decode(cfg)
		return type(data) == "table" and str(data.nonce) or nil
	end

	local function loadMore(from, params)
		local form = {{"action", "mangaverse_load_more"}, {"nonce", nonce or ""}, {"lang", site}}
		for _, kv in ipairs(params) do
			form[#form + 1] = kv
		end
		local body = Http.post(BASE .. "/wp-admin/admin-ajax.php", Http.form(form),
			{Referer = from, Origin = BASE, ["X-Requested-With"] = "XMLHttpRequest"}, "application/x-www-form-urlencoded")
		local data = Json.decode(body)
		data = type(data) == "table" and type(data.data) == "table" and data.data or {}
		return Html.parse(str(data.html) or "<div></div>", BASE .. "/"), data.has_more == true
	end

	local function cards(doc, dt)
		for _, a in ipairs(doc:select(".series-card a.series-card-link")) do
			local t = a:selectFirst(".series-card-title")
			local thumb = a:selectFirst(".series-card-thumb")
			local cover = thumb and string.match(thumb:attr("style"), "url%('([^']+)'%)")
			U.addManga(dt, p, t and t:text() or "", a:attr("abs:href"), original(cover))
		end
	end

	-- the home page's series grid, then the theme's "load more", one page each
	function p:getPopularManga(page, dt)
		if page == 1 or not nonce then
			local doc, body = Http.getDocument(home, H(BASE .. "/"))
			nonce = readNonce(body)
			cards(doc, dt)
			dt.NoPages = doc:selectFirst("#load-more-series-grid") == nil
			return
		end
		local doc, more = loadMore(home, {{"type", "series_grid"}, {"page", tostring(page)}})
		cards(doc, dt)
		dt.NoPages = not more
	end

	-- the theme's latest feed mixes every language
	p.getLatestManga = p.getPopularManga

	function p:searchManga(query, page, dt)
		local q = Engines.decodeSearch(query)
		if q == "" then
			return p:getPopularManga(page, dt)
		end
		local doc = Http.getDocument(home .. "?" .. Http.form({{"s", q}, {"lang", site}}), H())
		for _, a in ipairs(doc:select(".search-series-results .series-card a.series-card-link")) do
			local t = a:selectFirst(".series-card-title")
			local thumb = a:selectFirst(".series-card-thumb")
			local cover = thumb and string.match(thumb:attr("style"), "url%('([^']+)'%)")
			U.addManga(dt, p, t and t:text() or "", a:attr("abs:href"), original(cover))
		end
		dt.NoPages = true
	end

	local function addChapters(doc, list)
		for _, a in ipairs(doc:select("article.chapter-item a.chapter-link")) do
			local t = a:selectFirst(".chapter-title")
			local href = a:attr("abs:href")
			if t and href ~= "" then
				list[#list + 1] = {Name = U.trim(t:text()), Link = U.pathOf(href, BASE)}
			end
		end
	end

	-- the series page shows the newest chapters, the theme's "load more" the others
	function p:getChapters(manga, dt)
		local url = U.absolute(BASE, manga.Link)
		local doc, body = Http.getDocument(url, H())
		local desc = doc:selectFirst(".series-description")
		dt.Description = Engines.buildInfo({}, desc and U.trim(desc:text()) or "")
		local img = doc:selectFirst(".series-header-thumbnail img")
		local cover = img and img:attr("abs:src") or ""
		if cover ~= "" then
			manga.NewImageLink = Http.image(original(cover), BASE .. "/")
		end
		local list = {}
		addChapters(doc, list)
		local button = doc:selectFirst("#load-more-series")
		if button then
			nonce = readNonce(body) or nonce
			local page = 2
			while page <= 200 do
				local more, hasMore = loadMore(url, {{"type", "series"}, {"page", tostring(page)},
					{"category_id", button:attr("data-category")}, {"order", "desc"}})
				local before = #list
				addChapters(more, list)
				if not hasMore or #list == before then
					break
				end
				page = page + 1
			end
		end
		-- newest first on the site; Otakio stores them oldest first
		for i = #list, 1, -1 do
			local c = list[i]
			dt[#dt + 1] = {Name = c.Name, Link = c.Link, Pages = {}, Manga = manga}
		end
	end

	function p:prepareChapter(chapter, dt)
		local doc = Http.getDocument(U.absolute(BASE, chapter.Link), H())
		for _, img in ipairs(doc:select(".entry-content figure > img")) do
			local src = img:attr("abs:data-src")
			if src == "" then
				src = img:attr("abs:src")
			end
			if src ~= "" then
				dt[#dt + 1] = src
			end
		end
	end

	function p:loadChapterPage(link, dt)
		dt.Link = Http.image(link, BASE .. "/")
	end
	return p
end

build("ar", "ar", "Manga Club (AR)", "OTAKIO_MANGACLUB_AR")
build("de", "de", "Manga Club (DE)", "OTAKIO_MANGACLUB_DE")
build("en", "en", "Manga Club", "OTAKIO_MANGACLUB_EN")
build("es", "es", "Manga Club (ES)", "OTAKIO_MANGACLUB_ES")
build("fr", "fr", "Manga Club (FR)", "OTAKIO_MANGACLUB_FR")
build("id", "id", "Manga Club (ID)", "OTAKIO_MANGACLUB_ID")
build("pt-BR", "pt", "Manga Club (PT-BR)", "OTAKIO_MANGACLUB_PTBR")
build("ru", "ru", "Manga Club (RU)", "OTAKIO_MANGACLUB_RU")
