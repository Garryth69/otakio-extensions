-- @id otakio.chikari
-- @name Chikari
-- @lang en
-- @version 1
-- @nsfw false
-- @baseUrl https://chikari.moe
-- Native Otakio extension: Chikari, an English manga/manhwa/manhua reader with a public JSON API. Adapted from
-- keiyoushi's Chikari (Apache-2.0). The API asks for a human check only after too many requests, so Otakio keeps
-- its requests slow and few; it never tries to pass that check. Only safe and suggestive series are listed.

local U = Engines.util
local BASE = "https://chikari.moe"
local API = BASE .. "/api"
local PAGE = 36
local FILTER = "&type=manga&type=manhwa&type=manhua&content_rating=safe,suggestive"

local find, match, gsub = string.find, string.match, string.gsub
local sub = string.rawsub or string.sub

local p = U.newParser({id = "OTAKIO_CHIKARI", name = "Chikari", baseUrl = BASE, lang = "en", version = 1,
	engine = "native"}, {})

local function str(v)
	return type(v) == "string" and v ~= "" and v or nil
end

local function api(path, referer)
	local data = Json.decode(Http.get(API .. path, {Accept = "application/json", Referer = referer or (BASE .. "/")}) or "",
		4000)
	return type(data) == "table" and data or {}
end

local function list(dt, page, sort, query)
	local data = api("/series?sort=" .. sort .. (sort == "trending-week" and "&period=week" or "") ..
		(query and ("&q=" .. Http.encode(query)) or "") .. FILTER .. "&limit=" .. PAGE .. "&offset=" .. ((page - 1) * PAGE))
	for _, m in ipairs(type(data.items) == "table" and data.items or {}) do
		if type(m) == "table" and str(m.slug) and str(m.title) then
			U.addManga(dt, p, m.title, BASE .. "/series/" .. m.slug, str(m.cover_url))
		end
	end
	dt.NoPages = page * PAGE >= (tonumber(data.total) or 0)
end

function p:getPopularManga(page, dt)
	list(dt, page, "popular")
end

function p:getLatestManga(page, dt)
	list(dt, page, "updated")
end

function p:searchManga(query, page, dt)
	list(dt, page, "popular", U.trim(Engines.decodeSearch(query)))
end

local function num(v)
	v = tonumber(v)
	if not v then
		return nil
	end
	return v == math.floor(v) and tostring(math.floor(v)) or tostring(v)
end

local STATUS = {releasing = "Ongoing", completed = "Completed", hiatus = "Hiatus", cancelled = "Cancelled"}

function p:getChapters(manga, dt)
	local slug = match(manga.Link or "", "/series/([^/?#]+)")
	if not slug then
		return
	end
	local page = BASE .. "/series/" .. slug
	local d = api("/series/" .. slug, page)
	local authors, artists, genres = {}, {}, {}
	for _, a in ipairs(type(d.authors) == "table" and d.authors or {}) do
		if type(a) == "table" and str(a.name) then
			local t = a.role == "artist" and artists or authors
			t[#t + 1] = a.name
		end
	end
	for _, g in ipairs(type(d.genres) == "table" and d.genres or {}) do
		if type(g) == "table" and str(g.name) then
			genres[#genres + 1] = g.name
		end
	end
	dt.Description = Engines.buildInfo({Author = table.concat(authors, ", "), Artist = table.concat(artists, ", "),
		Status = STATUS[d.status], Genres = genres}, str(d.description) or "")
	if str(d.cover_url) then
		manga.NewImageLink = Http.image(d.cover_url, BASE .. "/")
	end

	local all = {}
	repeat
		local data = api("/series/" .. slug .. "/chapters?order=desc&limit=200&offset=" .. #all, page)
		local items = type(data.items) == "table" and data.items or {}
		for _, c in ipairs(items) do
			all[#all + 1] = c
		end
	until #items == 0 or #all >= (tonumber(data.total) or 0) or #all > 20000

	-- newest first from the API; Otakio stores them oldest first. A chapter several groups translated is listed per group.
	for i = #all, 1, -1 do
		local c = all[i]
		if type(c) == "table" then
			local token = num(c.number) or "oneshot"
			local name = c.number and ("Chapter " .. token) or "Oneshot"
			local title = str(c.title) and U.trim(gsub(gsub(c.title, "^%s*[Cc][Hh][Aa]?[Pp]?[Tt]?[Ee]?[Rr]?%.?%s*[%d%.]+%s*[%-:%.]?%s*", ""),
				"^%s*[%d%.]+%s*:%s*", ""))
			if title and title ~= "" then
				name = name .. ": " .. title
			end
			local date = str(c.created_at) and sub(c.created_at, 1, 10) or nil
			local base = "/series/" .. slug .. "/" .. token
			local scans = type(c.scans) == "table" and c.scans or {}
			if #scans == 0 then
				dt[#dt + 1] = {Name = name, Link = base, Date = date, Pages = {}, Manga = manga}
			else
				for _, s in ipairs(scans) do
					if type(s) == "table" and str(s.slug) then
						dt[#dt + 1] = {Name = name .. (#scans > 1 and str(s.name) and (" [" .. s.name .. "]") or ""),
							Link = base .. "?scan=" .. s.slug, Date = date, Pages = {}, Manga = manga}
					end
				end
			end
		end
		if i % 300 == 0 then
			coroutine.yield(false)
		end
	end
end

function p:prepareChapter(chapter, dt)
	local slug, number = match(chapter.Link or "", "^/series/([^/]+)/([^/?]+)")
	local scan = match(chapter.Link or "", "%?scan=(.+)$") or ""
	if not slug then
		return
	end
	local data = api("/series/" .. slug .. "/chapters/" .. number .. (scan ~= "" and ("?scan=" .. scan) or ""),
		BASE .. chapter.Link)
	for _, url in ipairs(type(data.pages) == "table" and data.pages or {}) do
		if str(url) then
			dt[#dt + 1] = url
		end
	end
end

function p:loadChapterPage(link, dt)
	dt.Link = Http.image(link, BASE .. "/")
end
