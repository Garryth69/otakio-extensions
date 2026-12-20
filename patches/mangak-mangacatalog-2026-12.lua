-- Engine patch for apps up to 1.1.6 (the fix ships in engines_extra.lua with the next release).
--  * MangaK (Comizy, MangaBuddy, Toonily.me): chapter pages moved from initialChapter.images (URL strings) to
--    initialChapter.pages ({url, width, height}).
--  * MangaCatalog (ReadSNK, Read Chainsaw Man, Read Jujutsu Kaisen...): the sites' new layout lists chapters as
--    li[data-chapter-entry] > a and shows pages as figure[data-page-slot] img.
-- Each wrapper runs the old code first and only steps in when it found nothing.
local U = Engines.util
local trim, pathOf, absolute, headers = U.trim, U.pathOf, U.absolute, U.headers

local baseK = Engines.MangaK
Engines.MangaK = function(cfg)
	local p = baseK(cfg)
	local prepare = p.prepareChapter
	function p:prepareChapter(chapter, dt)
		prepare(self, chapter, dt)
		if #dt > 0 then
			return
		end
		local body = Http.get(absolute(cfg.baseUrl, chapter.Link), headers(self))
		coroutine.yield(false)
		local props = (Engines.extractNextJs(body, function(t)
			return t.pageProps ~= nil
		end) or {}).pageProps or {}
		local pages = (props.initialChapter or {}).pages
		for _, pg in ipairs(type(pages) == "table" and pages or {}) do
			local url = type(pg) == "table" and pg.url or pg
			if type(url) == "string" and url ~= "" then
				dt[#dt + 1] = Http.image(url, cfg.baseUrl .. "/")
			end
		end
	end
	return p
end

local baseC = Engines.MangaCatalog
Engines.MangaCatalog = function(cfg)
	local p = baseC(cfg)
	local getChapters, prepare = p.getChapters, p.prepareChapter
	function p:getChapters(manga, dt)
		getChapters(self, manga, dt)
		if #dt > 0 then
			return
		end
		local doc = Http.getDocument(absolute(cfg.baseUrl, manga.Link), headers(self))
		coroutine.yield(false)
		local out, seen = {}, {}
		for _, a in ipairs(doc:select("li[data-chapter-entry] > a[href]")) do
			local href = a:attr("abs:href")
			if href ~= "" and not seen[href] then
				seen[href] = true
				local nameEl = a:selectFirst(".chapter-row-copy")
				local name = trim(nameEl and nameEl:text() or "")
				local t = a:selectFirst("time[datetime]")
				out[#out + 1] = {
					Name = name ~= "" and name or trim(a:text()),
					Link = pathOf(href),
					Date = t and string.sub(t:attr("datetime"), 1, 10) or nil,
				}
			end
		end
		-- the sites list newest first; Otakio stores oldest first
		for i = #out, 1, -1 do
			local c = out[i]
			dt[#dt + 1] = {Name = c.Name, Link = c.Link, Date = c.Date, Pages = {}, Manga = manga}
		end
	end
	function p:prepareChapter(chapter, dt)
		prepare(self, chapter, dt)
		if #dt > 0 then
			return
		end
		local url = absolute(cfg.baseUrl, chapter.Link)
		local doc = Http.getDocument(url, headers(self))
		for _, img in ipairs(doc:select("figure[data-page-slot] img")) do
			local src = img:attr("abs:src")
			if src ~= "" and not src:find("^data:") then
				dt[#dt + 1] = Http.image(src, url)
			end
		end
	end
	return p
end
