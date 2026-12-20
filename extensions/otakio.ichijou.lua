-- @id otakio.ichijou
-- @name Ichijou Translations
-- @lang es
-- @version 1
-- @nsfw false
-- @baseUrl https://ichijoutranslations.com
-- Native Otakio extension: Ichijou Translations, a Spanish scanlation group with a public JSON API. Adapted from
-- keiyoushi's Ichijou (Apache-2.0). Page links are signed by the site and last about an hour.

local U = Engines.util
local BASE = "https://ichijoutranslations.com"
local API = "https://api.ichijoutranslations.com/api"
local TYPES = {13, 14, 15, 16} -- manga, manhwa, manhua, one shot (novels are left out)

local match, gsub, lower = string.match, string.gsub, string.lower
local sub = string.rawsub or string.sub

local p = U.newParser({id = "OTAKIO_ICHIJOU", name = "Ichijou Translations", baseUrl = BASE, lang = "es", version = 1,
	engine = "native"}, {})

local function str(v)
	return type(v) == "string" and v ~= "" and v or nil
end

local function api(path)
	local data = Json.decode(Http.get(API .. path, {Accept = "application/json", Referer = BASE .. "/"}) or "", 4000)
	return type(data) == "table" and type(data.data) == "table" and data.data or {}
end

local function coverOf(images)
	local card, cover
	for _, im in ipairs(type(images) == "table" and images or {}) do
		if type(im) == "table" then
			local code = type(im.image_type) == "table" and im.image_type.code or im.imageTypeCode
			local url = str(im.image_url) or str(im.imageUrl)
			if url and code == "card" then
				card = card or url
			elseif url and code == "cover" then
				cover = cover or url
			end
		end
	end
	return card or cover
end

local function catalogue(query)
	local all, seen = {}, {}
	for _, t in ipairs(TYPES) do
		local page = 1
		repeat
			local d = api("/home/explore?page=" .. page .. "&limit=24&type=" .. t .. "&search=" .. Http.encode(query or "") ..
				"&sortBy=title&sortOrder=ASC")
			for _, w in ipairs(type(d.data) == "table" and d.data or {}) do
				if type(w) == "table" and w.id and not seen[w.id] then
					seen[w.id] = true
					all[#all + 1] = w
				end
			end
			page = page + 1
		until not (type(d.meta) == "table" and d.meta.hasNext == true) or page > 50
	end
	table.sort(all, function(a, b) return (tonumber(a.viewCount) or 0) > (tonumber(b.viewCount) or 0) end)
	return all
end

local function add(dt, w)
	if str(w.title) and str(w.slug) then
		U.addManga(dt, p, w.title, BASE .. "/obras/" .. tostring(w.id) .. "-" .. w.slug, coverOf(w.workImages))
	end
end

function p:getPopularManga(page, dt)
	for _, w in ipairs(catalogue("")) do
		add(dt, w)
	end
	dt.NoPages = true
end

function p:getLatestManga(page, dt)
	local byId = {}
	for _, w in ipairs(catalogue("")) do
		byId[w.id] = w
	end
	local home = api("/home")
	local seen = {}
	for _, c in ipairs(type(home.newChaptersMangas) == "table" and home.newChaptersMangas or {}) do
		local w = type(c) == "table" and byId[c.workId]
		if w and not seen[w.id] then
			seen[w.id] = true
			add(dt, w)
		end
	end
	dt.NoPages = true
end

function p:searchManga(query, page, dt)
	for _, w in ipairs(catalogue(U.trim(Engines.decodeSearch(query)))) do
		add(dt, w)
	end
	dt.NoPages = true
end

local STATUS = {finalized = "Finalizado", ["on-broadcast"] = "En emisión", ["in-translation"] = "En traducción"}

function p:getChapters(manga, dt)
	local id = match(manga.Link or "", "/obras/(%d+)")
	if not id then
		return
	end
	local w = api("/home/works/" .. id)
	local genres = {}
	for _, g in ipairs(api("/home/genres/work/" .. id)) do
		if type(g) == "table" and str(g.name) then
			genres[#genres + 1] = g.name
		end
	end
	local status = type(w.publicationStatus) == "table" and STATUS[w.publicationStatus.code] or nil
	dt.Description = Engines.buildInfo({Status = status, Genres = genres}, str(w.synopsis) or "")
	if coverOf(w.workImages) then
		manga.NewImageLink = Http.image(coverOf(w.workImages), BASE .. "/")
	end

	local content = api("/home/getContentWork/work/" .. id)
	local list, seen = {}, {}
	local function addChapters(chs, vol)
		local sorted = {}
		for _, c in ipairs(type(chs) == "table" and chs or {}) do
			if type(c) == "table" and c.id and c.needLectorImages == true then
				sorted[#sorted + 1] = c
			end
		end
		table.sort(sorted, function(a, b) return (tonumber(a.orderIndex) or 0) < (tonumber(b.orderIndex) or 0) end)
		for _, c in ipairs(sorted) do
			if not seen[c.id] then
				seen[c.id] = true
				local name = "Cap. " .. tostring(c.displayNumber or "")
				if vol then
					name = "Vol. " .. vol .. " - " .. name
				end
				if str(c.title) then
					name = name .. " - " .. c.title
				end
				list[#list + 1] = {Name = name, Link = "/obras/" .. id .. "/capitulo/" .. tostring(c.id),
					Date = str(c.createdAt) and sub(c.createdAt, 1, 10) or nil}
			end
		end
	end
	addChapters(content.chapters)
	local vols = {}
	for _, v in ipairs(type(content.volumes) == "table" and content.volumes or {}) do
		if type(v) == "table" then
			vols[#vols + 1] = v
		end
	end
	table.sort(vols, function(a, b) return (tonumber(a.orderIndex) or 0) < (tonumber(b.orderIndex) or 0) end)
	for _, v in ipairs(vols) do
		addChapters(v.chapters, v.displayNumber and tostring(v.displayNumber) or nil)
	end
	-- loose chapters, then volumes, each in reading order: oldest first, as Otakio stores them
	for _, c in ipairs(list) do
		dt[#dt + 1] = {Name = c.Name, Link = c.Link, Date = c.Date, Pages = {}, Manga = manga}
	end
end

function p:prepareChapter(chapter, dt)
	local workId, chapterId = match(chapter.Link or "", "/obras/(%d+)/capitulo/(%d+)")
	if not workId then
		return
	end
	local d = api("/home/works/" .. workId .. "/chapters/" .. chapterId)
	local images = type(d.chapter) == "table" and type(d.chapter.images) == "table" and d.chapter.images or {}
	local pages = {}
	for _, im in ipairs(images) do
		if type(im) == "table" and str(im.imageUrl) then
			pages[#pages + 1] = im
		end
	end
	table.sort(pages, function(a, b) return (tonumber(a.pageIndex) or 0) < (tonumber(b.pageIndex) or 0) end)
	for _, im in ipairs(pages) do
		dt[#dt + 1] = im.imageUrl
	end
end

function p:loadChapterPage(link, dt)
	dt.Link = Http.image(link, BASE .. "/")
end
