-- @id otakio.imperiodabritannia
-- @name Sagrado Império da Britannia
-- @lang pt-BR
-- @version 1
-- @nsfw false
-- @baseUrl https://imperiodabritannia.net
-- Native Otakio extension: Sagrado Império da Britannia, a Brazilian scanlation site on the MangoTheme API. Its API
-- answers in plain JSON when the reader's "X-Noencryptionbritta" header is sent, as keiyoushi's ImperioDaBritannia
-- (Apache-2.0) does. Chapters behind the site's paywall are left out.

local U = Engines.util
local BASE = "https://imperiodabritannia.net"
local API = "https://api.imperiodabritannia.net/api"
local CDN = "https://cdn.imperiodabritannia.net"
local LIMIT = 24

local match, format = string.match, string.format
local sub = string.rawsub or string.sub

local p = U.newParser({id = "OTAKIO_IMPERIODABRITANNIA", name = "Sagrado Império da Britannia", baseUrl = BASE,
	lang = "pt-BR", version = 1, engine = "native"}, {})

local function str(v)
	return type(v) == "string" and v ~= "" and v or nil
end

local function getJson(path)
	local body = Http.get(API .. path, {Accept = "application/json", Referer = BASE .. "/", ["X-Noencryptionbritta"] = "1",
		["X-Brit-Cache"] = "true"})
	local data = Json.decode(body or "", 4000)
	return type(data) == "table" and data or {}
end

local function absolute(url, base)
	url = str(url)
	if not url then
		return nil
	end
	return sub(url, 1, 1) == "/" and (base .. url) or url
end

local function addAll(dt, list)
	for _, m in ipairs(type(list) == "table" and list or {}) do
		if type(m) == "table" and m.id and str(m.nome) then
			U.addManga(dt, p, m.nome, BASE .. "/manga/" .. tostring(m.id), absolute(m.imagem, CDN))
		end
	end
end

local function list(page, dt, extra)
	local data = getJson("/obras?pagina=" .. page .. "&limite=" .. LIMIT .. extra)
	addAll(dt, data.obras)
	local pg = type(data.pagination) == "table" and data.pagination or {}
	dt.NoPages = pg.hasNextPage ~= true
end

function p:getPopularManga(page, dt)
	list(page, dt, "&ordenar=populares")
end

function p:getLatestManga(page, dt)
	list(page, dt, "&ordenar=recentes")
end

function p:searchManga(query, page, dt)
	list(page, dt, "&busca=" .. Http.encode(U.trim(Engines.decodeSearch(query))))
end

local function numberText(n)
	local v = tonumber(n)
	if not v then
		return tostring(n)
	end
	return v == math.floor(v) and format("%d", v) or tostring(v)
end

function p:getChapters(manga, dt)
	local id = match(manga.Link or "", "/manga/(%d+)") or match(manga.Link or "", "/obra/(%d+)")
	if not id then
		return
	end
	local data = getJson("/obras/" .. id)
	local m = type(data.obra) == "table" and data.obra or data
	local tags = {}
	for _, t in ipairs(type(m.tags) == "table" and m.tags or {}) do
		local name = type(t) == "table" and str(t.nome) or str(t)
		if name then
			tags[#tags + 1] = name
		end
	end
	dt.Description = Engines.buildInfo({Status = str(m.status_nome), Genres = tags}, str(m.descricao) or "")
	if absolute(m.imagem, CDN) then
		manga.NewImageLink = Http.image(absolute(m.imagem, CDN), BASE .. "/")
	end
	local chapters = {}
	for _, c in ipairs(type(m.capitulos) == "table" and m.capitulos or {}) do
		if type(c) == "table" and c.numero ~= nil and c.paywall_bloqueado ~= true and c.paywall ~= true then
			local num = numberText(c.numero)
			local name = "Capítulo " .. num
			if str(c.nome) and c.nome ~= "Capítulo" then
				name = name .. " - " .. c.nome
			end
			chapters[#chapters + 1] = {n = tonumber(c.numero) or -1, Name = name, Link = "/obra/" .. id .. "/capitulo/" .. num,
				Date = str(c.criado_em) and sub(c.criado_em, 1, 10) or nil}
		end
	end
	-- Otakio stores oldest first
	table.sort(chapters, function(a, b) return a.n < b.n end)
	for _, c in ipairs(chapters) do
		dt[#dt + 1] = {Name = c.Name, Link = c.Link, Date = c.Date, Pages = {}, Manga = manga}
	end
end

function p:prepareChapter(chapter, dt)
	local id, num = match(chapter.Link or "", "/obra/(%d+)/capitulo/([^/?#]+)")
	if not id then
		return
	end
	local data = getJson("/obras/" .. id .. "/capitulos/" .. num)
	local ch = type(data.capitulo) == "table" and data.capitulo or {}
	local pages = {}
	for _, pg in ipairs(type(ch.paginas) == "table" and ch.paginas or {}) do
		if type(pg) == "table" and (pg.kind == nil or pg.kind == "page") and absolute(pg.cdn_id, CDN) then
			pages[#pages + 1] = pg
		end
	end
	table.sort(pages, function(a, b) return (tonumber(a.numero) or 0) < (tonumber(b.numero) or 0) end)
	for _, pg in ipairs(pages) do
		dt[#dt + 1] = absolute(pg.cdn_id, CDN)
	end
end

function p:loadChapterPage(link, dt)
	dt.Link = Http.image(link, BASE .. "/")
end
