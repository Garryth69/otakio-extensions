-- @id otakio.mangahome
-- @name MangaHome
-- @lang en
-- @version 1
-- @nsfw false
-- @baseUrl https://www.mangahome.com
-- Native Otakio extension: MangaHome (sister site of MangaHere/MangaTown). Its reader asks chapterfun.ashx for each
-- page and gets back a packed script ("eval(function(p,a,c,k,e,d)...") that holds the image address; Otakio unpacks it
-- the same way, like keiyoushi's MangaHome (Apache-2.0).

local U = Engines.util
local BASE = "https://www.mangahome.com"

local byte, char, find, match, gsub, gmatch = string.byte, string.char, string.find, string.match, string.gsub,
	string.gmatch
local sub = string.rawsub or string.sub -- byte-based: utils.lua makes string.sub UTF-8 aware
local floor = math.floor

local p = U.newParser({id = "OTAKIO_MANGAHOME", name = "MangaHome", baseUrl = BASE, lang = "en", version = 1,
	engine = "native"}, {})

local function H(referer)
	return {Referer = referer or (BASE .. "/")}
end

local function str(v)
	return type(v) == "string" and v ~= "" and v or nil
end

-------------------------------------------------------------------------------
-- Dean Edwards' packer
-------------------------------------------------------------------------------

-- word -> number in the packer's base (0-9, a-z, A-Z)
local function fromBase(word, base)
	local n = 0
	for i = 1, #word do
		local c = byte(word, i)
		local d
		if c >= 48 and c <= 57 then
			d = c - 48
		elseif c >= 97 and c <= 122 then
			d = c - 87
		elseif c >= 65 and c <= 90 then
			d = c - 29
		else
			return nil
		end
		if d >= base then
			return nil
		end
		n = n * base + d
	end
	return n
end

local function unpackJs(js)
	local payload, base, count, words = match(js, "}%('(.-)',%s*(%d+),%s*(%d+),%s*'(.-)'%.split%('|'%)")
	if not payload then
		return js
	end
	base = tonumber(base)
	payload = gsub(payload, "\\(.)", "%1")
	local k = {}
	local i = 0
	for w in gmatch(words .. "|", "([^|]*)|") do
		k[i] = w
		i = i + 1
	end
	return (gsub(payload, "[%w_]+", function(w)
		local n = fromBase(w, base)
		local r = n and k[n]
		if r and r ~= "" then
			return r
		end
	end))
end

-------------------------------------------------------------------------------
-- Lists
-------------------------------------------------------------------------------

local function list(dt, url)
	local doc = Http.getDocument(url, H())
	for _, li in ipairs(doc:select("ul.manga-list .post")) do
		local a = li:selectFirst("p.title a")
		local img = li:selectFirst("img")
		if a then
			local name = U.trim(a:text())
			if name == "" or find(name, "%.%.%.$") then
				name = a:attr("title")
			end
			U.addManga(dt, p, name, a:attr("abs:href"), img and img:attr("abs:src") or nil)
		end
	end
	dt.NoPages = doc:selectFirst(".page-nav a.next") == nil
end

function p:getPopularManga(page, dt)
	list(dt, BASE .. "/directory/" .. page .. ".htm")
end

function p:getLatestManga(page, dt)
	list(dt, BASE .. "/latest/" .. page .. ".html")
end

function p:searchManga(query, page, dt)
	list(dt, BASE .. "/search?page=" .. page .. "&name_method=cw&name=" .. Http.encode(Engines.decodeSearch(query)) ..
		"&advopts=1")
end

-------------------------------------------------------------------------------
-- Details, chapters, pages
-------------------------------------------------------------------------------

function p:getChapters(manga, dt)
	local doc = Http.getDocument(U.absolute(BASE, manga.Link), H())
	local detail = doc:selectFirst(".manga-detail")
	if detail then
		local info = detail:selectFirst(".detail-info")
		local function field(label)
			local out = {}
			for _, row in ipairs(info and info:select("p") or {}) do
				local span = row:selectFirst("span")
				if span and find(span:text(), label, 1, true) then
					for _, a in ipairs(row:select("a")) do
						out[#out + 1] = U.trim(a:text())
					end
					if #out == 0 then
						out[1] = U.trim(gsub(row:text(), "^.-:", ""))
					end
				end
			end
			return out
		end
		local genres = {}
		for _, row in ipairs(detail:select(".manga-detailmiddle p")) do
			local span = row:selectFirst("span")
			if span and find(span:text(), "Genre", 1, true) then
				for _, a in ipairs(row:select("a")) do
					genres[#genres + 1] = U.trim(a:text())
				end
			end
		end
		local desc = detail:selectFirst(".manga-detailmiddle p.hide.mobile-none")
		dt.Description = Engines.buildInfo({Author = table.concat(field("Author"), ", "),
			Artist = table.concat(field("Artist"), ", "), Status = field("Status")[1], Genres = genres},
			desc and U.trim(desc:text()) or "")
		local cover = detail:selectFirst("img.detail-cover")
		if cover and cover:attr("abs:src") ~= "" then
			manga.NewImageLink = Http.image(cover:attr("abs:src"), BASE .. "/")
		end
	end
	-- the site lists the newest chapter first; Otakio stores them oldest first
	local rows = doc:select("ul.detail-chlist > li")
	for i = #rows, 1, -1 do
		local li = rows[i]
		local a = li:selectFirst("a")
		if a then
			local num = a:selectFirst("span.pc-none")
			local vol = li:selectFirst("span.vol")
			local name = num and U.trim(num:text()) or ""
			if name == "Ch" then
				name = ""
			end
			local v = vol and U.trim(vol:text()) or ""
			if v ~= "" then
				name = name ~= "" and (name .. " - " .. v) or v
			end
			local time = li:selectFirst("span.time")
			dt[#dt + 1] = {Name = name ~= "" and name or "Ch 0", Link = U.pathOf(a:attr("abs:href")),
				Date = time and U.trim(gsub(time:text(), "^.-day ", "")) or nil, Pages = {}, Manga = manga}
		end
	end
end

function p:prepareChapter(chapter, dt)
	local url = gsub(U.absolute(BASE, chapter.Link), "/?$", "/")
	local html = Http.get(url, H())
	if find(html, "has been licensed", 1, true) then
		return
	end
	local cid = match(html, "var chapter_id%s*=%s*(%d+)")
	local count = tonumber(match(html, "var imagecount%s*=%s*(%d+)"))
	if not cid or not count then
		return
	end
	for i = 1, count do
		dt[#dt + 1] = url .. "chapterfun.ashx?cid=" .. cid .. "&page=" .. i .. "&key="
	end
end

function p:loadChapterPage(link, dt)
	local referer = match(link, "^(.-)chapterfun%.ashx") or (BASE .. "/")
	local js = unpackJs(Http.get(link, {Referer = referer, ["X-Requested-With"] = "XMLHttpRequest"}))
	local host = match(js, 'var pix="([^"]+)"')
	local path = match(js, 'var pvalue=%["([^"]+)"')
	if host and path then
		local url = host .. path
		if sub(url, 1, 2) == "//" then
			url = "https:" .. url
		end
		dt.Link = Http.image(url, BASE .. "/")
	end
end
