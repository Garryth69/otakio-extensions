-- @id otakio.vyvymanga
-- @name VyvyManga
-- @lang en
-- @version 1
-- @nsfw false
-- @baseUrl https://mangavyvy.net
-- Native Otakio extension: VyvyManga, a large English catalog. Its chapter links are signed and expire after a few
-- hours, so Otakio keeps the series page and the chapter's id, and asks for a fresh link when the chapter is opened,
-- like keiyoushi's VyvyManga (Apache-2.0).

local U = Engines.util
local BASE = "https://mangavyvy.net"

local find, match, gsub = string.find, string.match, string.gsub

local p = U.newParser({id = "OTAKIO_VYVYMANGA", name = "VyvyManga", baseUrl = BASE, lang = "en", version = 1,
	engine = "native"}, {})

local function H(referer)
	return {Referer = referer or (BASE .. "/")}
end

local function list(dt, url)
	local doc = Http.getDocument(url, H())
	for _, item in ipairs(doc:select(".comic-item")) do
		local a = item:selectFirst("a")
		local t = item:selectFirst(".comic-title")
		local img = item:selectFirst(".comic-image img")
		if a and t then
			U.addManga(dt, p, U.trim(t:text()), a:attr("abs:href"), img and img:attr("abs:data-src") or nil)
		end
	end
	dt.NoPages = doc:selectFirst("[rel=next]") == nil
end

function p:getPopularManga(page, dt)
	list(dt, BASE .. "/search?page=" .. page)
end

function p:getLatestManga(page, dt)
	list(dt, BASE .. "/search?sort=updated_at&page=" .. page)
end

function p:searchManga(query, page, dt)
	list(dt, BASE .. "/search?q=" .. Http.encode(Engines.decodeSearch(query)) .. "&page=" .. page)
end

local function texts(doc, label, sel)
	local out = {}
	for _, pre in ipairs(doc:select(".pre-title")) do
		if find(pre:text(), label, 1, true) then
			local parent = pre:parentElement()
			for _, a in ipairs(parent and parent:select(sel or "a") or {}) do
				local t = U.trim(a:text())
				if t ~= "" then
					out[#out + 1] = t
				end
			end
		end
	end
	return out
end

function p:getChapters(manga, dt)
	local url = U.absolute(BASE, gsub(manga.Link or "", "#.*$", ""))
	local doc = Http.getDocument(url, H())
	local summary = doc:selectFirst(".summary > .content")
	local status = texts(doc, "Status", "span:not(.space):not(.pre-title)")[1]
	dt.Description = Engines.buildInfo({Author = table.concat(texts(doc, "Author"), ", "),
		Artist = table.concat(texts(doc, "Artist"), ", "), Status = status, Genres = texts(doc, "Genres")},
		summary and U.trim(summary:text()) or "")
	local cover = doc:selectFirst(".img-manga img")
	if cover and cover:attr("abs:src") ~= "" then
		manga.NewImageLink = Http.image(cover:attr("abs:src"), BASE .. "/")
	end
	local path = U.pathOf(url)
	-- the site lists the newest chapter first; Otakio stores them oldest first
	local rows = doc:select(".list-group > a")
	for i = #rows, 1, -1 do
		local a = rows[i]
		local span = a:selectFirst("span")
		local id = a:attr("id")
		if span and id ~= "" then
			local info = a:selectFirst("p")
			local date = info and U.trim(gsub(info:text(), "^Uploaded by.-%s%s", "")) or nil
			dt[#dt + 1] = {Name = U.trim(span:text()), Link = path .. "#" .. id, Date = date, Pages = {}, Manga = manga}
		end
	end
end

function p:prepareChapter(chapter, dt)
	local path, id = match(chapter.Link or "", "^(.-)#(.+)$")
	if not path then
		return
	end
	local mangaUrl = U.absolute(BASE, path)
	local doc = Http.getDocument(mangaUrl, H())
	local link
	for _, a in ipairs(doc:select(".list-group > a")) do
		if a:attr("id") == id then
			link = a:attr("abs:href")
			break
		end
	end
	if not link or link == "" then
		return
	end
	local reader = Http.getDocument(link, H(mangaUrl))
	for _, img in ipairs(reader:select("img.d-block")) do
		local src = img:attr("abs:data-src")
		if src ~= "" then
			dt[#dt + 1] = src
		end
	end
end

function p:loadChapterPage(link, dt)
	dt.Link = Http.image(link, BASE .. "/")
end
