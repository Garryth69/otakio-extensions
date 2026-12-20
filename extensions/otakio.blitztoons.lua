-- @id otakio.blitztoons
-- @name Blitz Toons
-- @lang pt-BR
-- @version 2
-- @nsfw false
-- @baseUrl https://blitztoons.com
-- Native Otakio extension: Blitz Toons, a Brazilian scanlation site. Its reader asks /api/paginas for the page list
-- with an HMAC-SHA256 signature of the chapter's page token, using the key in its own reader.js; Otakio signs the same
-- way, like keiyoushi's BlitzToons (Apache-2.0).

local U = Engines.util
local BASE = "https://blitztoons.com"

local byte, char, rep, find, match, gsub, gmatch = string.byte, string.char, string.rep, string.find, string.match,
	string.gsub, string.gmatch
local sub = string.rawsub or string.sub
local bxor = bit.bxor

local p = U.newParser({id = "OTAKIO_BLITZTOONS", name = "Blitz Toons", baseUrl = BASE, lang = "pt-BR", version = 2,
	engine = "native"}, {})

local function H(referer)
	return {Referer = referer or (BASE .. "/")}
end

-------------------------------------------------------------------------------
-- HMAC-SHA256 (the app's Sha256 returns hex)
-------------------------------------------------------------------------------

local function unhex(h)
	return (gsub(h, "%x%x", function(x)
		return char(tonumber(x, 16))
	end))
end

local function xorPad(key, v)
	local out = {}
	for i = 1, 64 do
		out[i] = char(bxor(byte(key, i), v))
	end
	return table.concat(out)
end

local function hmacSha256(key, msg)
	if #key > 64 then
		key = unhex(Sha256(key))
	end
	key = key .. rep("\0", 64 - #key)
	return unhex(Sha256(xorPad(key, 0x5c) .. unhex(Sha256(xorPad(key, 0x36) .. msg))))
end

local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"

local function base64url(s)
	local out = {}
	for i = 1, #s, 3 do
		local a, b, c = byte(s, i, i + 2)
		local n = a * 65536 + (b or 0) * 256 + (c or 0)
		local chars = 2 + (b and 1 or 0) + (c and 1 or 0)
		for j = 1, chars do
			local v = math.floor(n / 2 ^ (6 * (4 - j))) % 64
			out[#out + 1] = sub(B64, v + 1, v + 1)
		end
	end
	return table.concat(out)
end

-------------------------------------------------------------------------------
-- Lists
-------------------------------------------------------------------------------

local function list(dt, url)
	local doc = Http.getDocument(url, H())
	for _, card in ipairs(doc:select("article.card")) do
		local a = card:selectFirst(".card-title a")
		local img = card:selectFirst(".card-cover img")
		if a then
			U.addManga(dt, p, U.trim(a:text()), a:attr("abs:href"), img and img:attr("abs:src") or nil)
		end
	end
	local next = false
	for _, a in ipairs(doc:select("nav.pager a")) do
		if find(a:text(), "Próxima", 1, true) then
			next = true
		end
	end
	dt.NoPages = not next
end

function p:getPopularManga(page, dt)
	list(dt, BASE .. "/obras?ordem=populares&p=" .. page)
end

function p:getLatestManga(page, dt)
	list(dt, BASE .. "/obras?ordem=recentes&p=" .. page)
end

function p:searchManga(query, page, dt)
	list(dt, BASE .. "/obras?q=" .. Http.encode(U.trim(Engines.decodeSearch(query))) .. "&p=" .. page)
end

-------------------------------------------------------------------------------
-- Details, chapters, pages
-------------------------------------------------------------------------------

local STATUS = {["em lançamento"] = "Em lançamento", completo = "Completo", hiato = "Hiato"}

function p:getChapters(manga, dt)
	local doc = Http.getDocument(U.absolute(BASE, manga.Link), H())
	local genres, seen = {}, {}
	for _, g in ipairs(doc:select(".sgenres span")) do
		local t = U.trim(g:text())
		if t ~= "" and not seen[t] then
			seen[t] = true
			genres[#genres + 1] = t
		end
	end
	local status
	for _, row in ipairs(doc:select(".smeta div")) do
		local dtEl, dd = row:selectFirst("dt"), row:selectFirst("dd")
		if dtEl and dd and find(dtEl:text(), "Status", 1, true) then
			status = U.trim(dd:text())
		end
	end
	local syn = doc:selectFirst(".syn")
	dt.Description = Engines.buildInfo({Status = status, Genres = genres}, syn and U.trim(syn:text()) or "")
	local cover = doc:selectFirst("img.sbanner-cover")
	if cover and cover:attr("abs:src") ~= "" then
		manga.NewImageLink = Http.image(cover:attr("abs:src"), BASE .. "/")
	end
	-- the site lists the newest chapter first; Otakio stores them oldest first
	local rows = doc:select("ul.chaplist li.chap")
	for i = #rows, 1, -1 do
		local li = rows[i]
		local a = li:selectFirst("a.chap-alvo")
		local nm = a and a:selectFirst(".chap-nome")
		if a and nm then
			local time = li:selectFirst("time[datetime]")
			local date = time and time:attr("datetime") or ""
			dt[#dt + 1] = {Name = U.trim(nm:text()), Link = U.pathOf(a:attr("abs:href")),
				Date = date ~= "" and sub(date, 1, 10) or nil, Pages = {}, Manga = manga}
		end
	end
end

local readerKeys = {}

local function readerKey(scriptUrl, referer)
	if readerKeys[scriptUrl] then
		return readerKeys[scriptUrl]
	end
	local js = Http.get(scriptUrl, H(referer))
	local key
	-- the key as char codes masked at run time:
	-- String.fromCharCode(...[69,124,...].map((t,e)=>t^e*7+3&31)), i.e. code ~ ((index * a + b) & m)
	local codes, ma, mb, mm = match(js,
		"String%.fromCharCode%(%.%.%.%[([%d,%s]+)%]%.map%(%(%w+,%s*%w+%)%s*=>%s*%w+%s*%^%s*%w+%s*%*%s*(%d+)%s*%+%s*(%d+)%s*&%s*(%d+)%s*%)")
	if codes then
		local out, i = {}, 0
		ma, mb, mm = tonumber(ma), tonumber(mb), tonumber(mm)
		for n in gmatch(codes, "%d+") do
			out[#out + 1] = string.char(bit.bxor(tonumber(n), bit.band(i * ma + mb, mm)))
			i = i + 1
		end
		key = table.concat(out)
	end
	-- the key split into pieces joined at run time: ["ab","cd",...].join("")
	local arr = not key and match(js, '%[("[^%]]-")%]%.join%(""%)')
	if arr then
		local parts = {}
		for s in gmatch(arr, '"([^"]*)"') do
			parts[#parts + 1] = s
		end
		key = table.concat(parts)
	end
	if not key or #key < 16 then
		key = match(js, '"([%w_%-]+)"%s*[,;)]')
		for s in gmatch(js, '"([%w_%-]+)"') do
			if #s == 32 then
				key = s
				break
			end
		end
	end
	readerKeys[scriptUrl] = key
	return key
end

function p:prepareChapter(chapter, dt)
	local url = U.absolute(BASE, chapter.Link)
	local doc = Http.getDocument(url, H())
	local block = doc:selectFirst("[data-block][data-pt]")
	local script = doc:selectFirst("script[src*=/reader.js]")
	local reader = doc:selectFirst("[data-reader]")
	if not block or not script then
		return
	end
	local token = block:attr("data-pt")
	local key = readerKey(script:attr("abs:src"), url)
	if not key or token == "" then
		return
	end
	local slug, num = match(chapter.Link, "/ler/([^/]+)/([^/?#]+)")
	slug = reader and reader:attr("data-slug") ~= "" and reader:attr("data-slug") or slug
	num = block:attr("data-num") ~= "" and block:attr("data-num") or num
	local sig = base64url(hmacSha256(key, "p|" .. token))
	local body = Http.get(BASE .. "/api/paginas/" .. Http.encode(slug) .. "/" .. Http.encode(num) .. "?t=" ..
		Http.encode(token), {Accept = "application/json", ["X-BT-P"] = sig, Referer = url})
	local data = Json.decode(body or "", 2000)
	for _, img in ipairs(type(data) == "table" and type(data.paginas) == "table" and data.paginas or {}) do
		if type(img) == "string" and img ~= "" then
			dt[#dt + 1] = img
		end
	end
end

function p:loadChapterPage(link, dt)
	dt.Link = Http.image(link, BASE .. "/")
end
