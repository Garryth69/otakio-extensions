-- @id otakio.submanhwa
-- @name Submanhwa
-- @lang es
-- @version 1
-- @nsfw true
-- @baseUrl https://submanhwa.com
-- Native Otakio extension: Submanhwa, a Spanish manhwa site (mostly adult titles). Adapted from keiyoushi's Submanhwa
-- (Apache-2.0). The site's library and search pages sit behind a Cloudflare check, so Otakio uses its open lists and
-- searches the title list the site sends to its own search box.

local U = Engines.util
local BASE = "https://submanhwa.com"

local find, match, gsub, gmatch, lower, char = string.find, string.match, string.gsub, string.gmatch, string.lower,
	string.char
local floor = math.floor

local p = U.newParser({id = "OTAKIO_SUBMANHWA", name = "Submanhwa", baseUrl = BASE, lang = "es", version = 1,
	engine = "native"}, {})

local function H(referer)
	return {Referer = referer or (BASE .. "/")}
end

local function utf8char(c)
	if c < 0x80 then
		return char(c)
	elseif c < 0x800 then
		return char(0xC0 + floor(c / 64), 0x80 + c % 64)
	end
	return char(0xE0 + floor(c / 4096), 0x80 + floor(c / 64) % 64, 0x80 + c % 64)
end

local function unescape(s)
	s = gsub(s, "\\u(%x%x%x%x)", function(h)
		return utf8char(tonumber(h, 16))
	end)
	return (gsub(s, "\\(.)", "%1"))
end

function p:getPopularManga(page, dt)
	local doc = Http.getDocument(BASE .. "/filterList?page=" .. page .. "&sortBy=views&asc=false", H())
	for _, card in ipairs(doc:select(".series-card")) do
		local a = card:selectFirst("a")
		local t = card:selectFirst(".series-title")
		local img = card:selectFirst("img")
		if a and t then
			U.addManga(dt, p, U.trim(t:text()), a:attr("abs:href"), img and img:attr("abs:src") or nil)
		end
	end
	dt.NoPages = doc:selectFirst("li a[rel=next]") == nil
end

function p:getLatestManga(page, dt)
	local doc = Http.getDocument(BASE .. "/", H())
	local seen = {}
	for _, card in ipairs(doc:select("article.up-card")) do
		local a = card:selectFirst("a.up-title")
		local img = card:selectFirst("img")
		if a and not seen[a:attr("abs:href")] then
			seen[a:attr("abs:href")] = true
			U.addManga(dt, p, U.trim(a:text()), a:attr("abs:href"), img and img:attr("abs:src") or nil)
		end
	end
	dt.NoPages = true
end

function p:searchManga(query, page, dt)
	query = lower(U.trim(Engines.decodeSearch(query)))
	if query == "" or page > 1 then
		dt.NoPages = true
		return
	end
	-- the search box's suggestion list holds every title
	local body = Http.get(BASE .. "/search?q=" .. Http.encode(query), {Accept = "application/json", Referer = BASE .. "/"})
	local n = 0
	for value, slug in gmatch(body or "", '{"value":"(.-)","data":"(.-)"}') do
		local title = unescape(value)
		if find(lower(title), query, 1, true) then
			U.addManga(dt, p, title, BASE .. "/serie/" .. unescape(slug), nil)
			n = n + 1
			if n >= 60 then
				break
			end
		end
	end
	dt.NoPages = true
end

function p:getChapters(manga, dt)
	local url = U.absolute(BASE, manga.Link)
	local doc = Http.getDocument(url, H())
	local info = doc:selectFirst(".sr-info")
	if info then
		local genres = {}
		for _, g in ipairs(info:select(".sr-badge.type, .sr-cat, .sr-tag")) do
			genres[#genres + 1] = U.trim(g:text())
		end
		local status = info:selectFirst(".ongoing") and "En curso" or info:selectFirst(".ended") and "Finalizado" or nil
		local summary = doc:selectFirst(".sr-summary > p")
		dt.Description = Engines.buildInfo({Status = status, Genres = genres}, summary and U.trim(summary:text()) or "")
	end
	local cover = doc:selectFirst("img.sr-cover")
	if cover and cover:attr("abs:src") ~= "" then
		manga.NewImageLink = Http.image(cover:attr("abs:src"), BASE .. "/")
	end
	local rating = doc:selectFirst("#item-rating")
	local id = rating and rating:attr("data-item") or ""
	if id == "" then
		return
	end
	local rows = {}
	local offset = 0
	repeat
		local data = Json.decode(Http.get(BASE .. "/lista-capitulos/serie/" .. id .. "?orden=desc&offset=" .. offset ..
			"&limit=50", {Accept = "application/json", Referer = url, ["X-Requested-With"] = "XMLHttpRequest"}) or "", 4000)
		if type(data) ~= "table" or type(data.html) ~= "string" then
			break
		end
		local frag = Html.parse("<div>" .. data.html .. "</div>", BASE .. "/")
		local found = 0
		for _, row in ipairs(frag:select("[id^=chapter-card]")) do
			local a = row:selectFirst("a.lc-t")
			if a then
				local d = row:selectFirst(".lc-d")
				rows[#rows + 1] = {Name = U.trim(a:text()), Link = U.pathOf(a:attr("abs:href")),
					Date = d and U.trim(gsub(d:text(), "^%S*%s", "")) or nil}
				found = found + 1
			end
		end
		offset = offset + 50
	until found == 0 or data.mas ~= true or offset > 10000
	-- newest first from the site; Otakio stores them oldest first
	for i = #rows, 1, -1 do
		local r = rows[i]
		dt[#dt + 1] = {Name = r.Name, Link = r.Link, Date = r.Date, Pages = {}, Manga = manga}
	end
end

function p:prepareChapter(chapter, dt)
	local doc = Http.getDocument(U.absolute(BASE, chapter.Link), H())
	for _, img in ipairs(doc:select("#all img")) do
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
