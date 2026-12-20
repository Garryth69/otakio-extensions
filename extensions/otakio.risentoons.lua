-- @id otakio.risentoons
-- @name Risentoons
-- @lang pt-BR
-- @version 1
-- @nsfw false
-- @baseUrl https://risentoons.xyz
-- Native Otakio extension: Risentoons, a Brazilian scanlation site with a JSON API. The API only answers its own
-- client, which sends an "X-Rip-Client" header; Otakio sends it too, like keiyoushi's Risentoons (Apache-2.0).

local U = Engines.util
local BASE = "https://risentoons.xyz"
local API = BASE .. "/api"

local match = string.match
local sub = string.rawsub or string.sub

local p = U.newParser({id = "OTAKIO_RISENTOONS", name = "Risentoons", baseUrl = BASE, lang = "pt-BR", version = 1,
	engine = "native"}, {})

local function str(v)
	return type(v) == "string" and v ~= "" and v or nil
end

local function api(path)
	local data = Json.decode(Http.get(API .. path, {Accept = "application/json", Referer = BASE .. "/",
		["X-Rip-Client"] = "V6"}) or "", 4000)
	return type(data) == "table" and data or {}
end

local function list(dt, page, extra)
	local data = api("/mangas?limit=24&page=" .. page .. extra)
	for _, m in ipairs(type(data.data) == "table" and data.data or {}) do
		if type(m) == "table" and str(m.slug) and str(m.title) then
			U.addManga(dt, p, m.title, BASE .. "/manga/" .. m.slug, str(m.cover_image) and (BASE .. m.cover_image) or nil)
		end
	end
	dt.NoPages = page * (tonumber(data.limit) or 24) >= (tonumber(data.total) or 0)
end

function p:getPopularManga(page, dt)
	list(dt, page, "&sort=views")
end

function p:getLatestManga(page, dt)
	list(dt, page, "")
end

function p:searchManga(query, page, dt)
	list(dt, page, "&search=" .. Http.encode(U.trim(Engines.decodeSearch(query))))
end

local STATUS = {ongoing = "Em andamento", completed = "Completo", hiatus = "Hiato", dropped = "Cancelado"}

local function num(v)
	v = tonumber(v) or 0
	return v == math.floor(v) and tostring(math.floor(v)) or tostring(v)
end

function p:getChapters(manga, dt)
	local slug = match(manga.Link or "", "/manga/([^/?#]+)")
	if not slug then
		return
	end
	local m = api("/mangas/" .. slug)
	m = type(m.data) == "table" and m.data or {}
	dt.Description = Engines.buildInfo({Author = str(m.author), Artist = str(m.artist), Status = STATUS[m.status],
		Genres = type(m.genres) == "table" and m.genres or {}}, str(m.synopsis) or "")
	if str(m.cover_image) then
		manga.NewImageLink = Http.image(BASE .. m.cover_image, BASE .. "/")
	end
	local data = api("/mangas/" .. slug .. "/chapters?order=desc")
	local chapters = type(data.chapters) == "table" and data.chapters or {}
	-- newest first from the API; Otakio stores them oldest first
	for i = #chapters, 1, -1 do
		local c = chapters[i]
		if type(c) == "table" and str(c.id) then
			local n = num(c.number)
			dt[#dt + 1] = {Name = str(c.title) or ("Capítulo " .. n), Link = "/biblioteca/" .. slug .. "/" .. n ..
				"/read?chapter=" .. c.id, Date = str(c.created_at) and sub(c.created_at, 1, 10) or nil, Pages = {},
				Manga = manga}
		end
	end
end

function p:prepareChapter(chapter, dt)
	local id = match(chapter.Link or "", "[?&]chapter=([^&#]+)")
	if not id then
		return
	end
	local data = api("/mangas/chapters/" .. id .. "/pages")
	local pages = {}
	for _, pg in ipairs(type(data.pages) == "table" and data.pages or {}) do
		if type(pg) == "table" and str(pg.image_url) then
			pages[#pages + 1] = pg
		end
	end
	table.sort(pages, function(a, b) return (tonumber(a.page_number) or 0) < (tonumber(b.page_number) or 0) end)
	for _, pg in ipairs(pages) do
		dt[#dt + 1] = BASE .. pg.image_url
	end
end

function p:loadChapterPage(link, dt)
	dt.Link = Http.image(link, BASE .. "/")
end
