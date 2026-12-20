-- @id otakio.cgbum
-- @name CGBUM
-- @lang id
-- @version 1
-- @nsfw false
-- @baseUrl https://cgbum.com
-- Native Otakio extension: CGBUM, an Indonesian comic site. Its reader asks /reader-access.php for the page list and
-- first gets a small proof of work (find a number whose SHA-256 with the seed starts with N zero bits), which its
-- browser worker solves on its own; Otakio solves it the same way, like keiyoushi's Cgbum (Apache-2.0).

local U = Engines.util
local BASE = "https://cgbum.com"

local find, match, gsub, rep = string.find, string.match, string.gsub, string.rep
local sub = string.rawsub or string.sub

local p = U.newParser({id = "OTAKIO_CGBUM", name = "CGBUM", baseUrl = BASE, lang = "id", version = 1,
	engine = "native"}, {})

local function H(referer)
	return {Referer = referer or (BASE .. "/")}
end

local function str(v)
	return type(v) == "string" and v ~= "" and v or nil
end

-- a session id like the reader's: 48 hex characters
local sid
do
	local seed = 0
	for c in string.gmatch(tostring({}) .. tostring(p), "%x") do
		seed = (seed * 16 + tonumber(c, 16)) % 2147483647
	end
	local t = {}
	for i = 1, 48 do
		seed = (seed * 16807 + i) % 2147483647
		t[i] = string.format("%x", seed % 16)
	end
	sid = table.concat(t)
end
local grant = ""

local function list(dt, url)
	local doc = Http.getDocument(url, H())
	for _, card in ipairs(doc:select("article.comic-card")) do
		local a = card:selectFirst("h3.comic-card-title a")
		local img = card:selectFirst("img")
		if a then
			U.addManga(dt, p, U.trim(a:text()), a:attr("abs:href"), img and img:attr("abs:src") or nil)
		end
	end
	dt.NoPages = doc:selectFirst("a[rel=next]") == nil
end

function p:getPopularManga(page, dt)
	list(dt, BASE .. "/populer?page=" .. page)
end

function p:getLatestManga(page, dt)
	list(dt, BASE .. "/daftar-komik?sort=latest&page=" .. page)
end

function p:searchManga(query, page, dt)
	list(dt, BASE .. "/cari?q=" .. Http.encode(U.trim(Engines.decodeSearch(query))) .. "&page=" .. page)
end

function p:getChapters(manga, dt)
	local doc = Http.getDocument(U.absolute(BASE, manga.Link), H())
	local function meta(label)
		for _, row in ipairs(doc:select(".meta-row")) do
			local l = row:selectFirst(".meta-label")
			local v = row:selectFirst(".meta-value")
			if l and v and find(l:text(), label, 1, true) then
				local t = U.trim(v:text())
				return t ~= "-" and t or nil
			end
		end
	end
	local genres = {}
	local kind = meta("Tipe")
	if kind then
		genres[1] = kind
	end
	for _, g in ipairs(doc:select(".comic-genres a.genre-pill")) do
		genres[#genres + 1] = U.trim(g:text())
	end
	local status = doc:selectFirst(".comic-cover .badge-status")
	local syn = doc:selectFirst(".synopsis-content")
	dt.Description = Engines.buildInfo({Author = meta("Author"), Status = status and U.trim(status:text()) or nil,
		Genres = genres}, syn and U.trim(syn:text()) or "")
	local cover = doc:selectFirst(".comic-cover img")
	if cover and cover:attr("abs:src") ~= "" then
		manga.NewImageLink = Http.image(cover:attr("abs:src"), BASE .. "/")
	end
	-- the site lists the newest chapter first; Otakio stores them oldest first
	local rows = doc:select(".chapter-grid a.ch-grid-item")
	for i = #rows, 1, -1 do
		local a = rows[i]
		dt[#dt + 1] = {Name = U.trim(a:text()), Link = U.pathOf(a:attr("abs:href")), Pages = {}, Manga = manga}
	end
end

-- smallest n with SHA-256(seed .. n) starting with `bits` zero bits (the app's Sha256 gives hex)
local function solve(seed, bits)
	local zeros = math.floor(bits / 4)
	local rest = bits % 4
	local limit = rest > 0 and 2 ^ (4 - rest) or nil
	local prefix = rep("0", zeros)
	local maxTries = 2 ^ math.min(bits, 24) * 32
	for n = 0, maxTries do
		local h = Sha256(seed .. n)
		if sub(h, 1, zeros) == prefix and (not limit or tonumber(sub(h, zeros + 1, zeros + 1), 16) < limit) then
			return tostring(n)
		end
		if n % 500 == 499 then
			coroutine.yield(false)
		end
	end
end

function p:prepareChapter(chapter, dt)
	local url = U.absolute(BASE, chapter.Link)
	local html = Http.get(url, H())
	local raw = match(html, "__READER_ACCESS%s*=%s*(%b{})")
	local access = raw and Json.decode(raw, 200)
	if type(access) ~= "table" or not str(access.endpoint) or not str(access.page) then
		return
	end
	local endpoint = U.absolute(BASE, access.endpoint)
	local headers = {Accept = "application/json", Referer = url, Origin = BASE, ["X-Reader-Access"] = "1"}
	local function call(body)
		local r = Json.decode(Http.request({url = endpoint, method = "POST", body = Json.encode(body), contentType = "json",
			headers = headers}) or "", 2000)
		return type(r) == "table" and r or {}
	end
	local res = call({sid = sid, page = access.page, token = grant})
	if type(res.challenge) == "table" and str(res.challenge.seed) and tonumber(res.challenge.difficulty) then
		local nonce = solve(res.challenge.seed, tonumber(res.challenge.difficulty))
		if not nonce then
			return
		end
		res = call({sid = sid, page = access.page, token = "", ticket = res.challenge.ticket, nonce = nonce})
	end
	if type(res.grant) == "table" and str(res.grant.token) then
		grant = res.grant.token
	end
	for _, img in ipairs(type(res.images) == "table" and res.images or {}) do
		if str(img) then
			dt[#dt + 1] = img
		end
	end
end

function p:loadChapterPage(link, dt)
	dt.Link = Http.image(link, BASE .. "/")
end
