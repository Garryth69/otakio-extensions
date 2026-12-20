-- @id otakio.characterdesignreferences
-- @name Character Design References
-- @lang en
-- @version 1
-- @nsfw false
-- @baseUrl https://characterdesignreferences.com
-- Native Otakio extension: Character Design References, galleries of animation art books, artist features and
-- challenge winners (Squarespace). Each post is one gallery, read as a single chapter. Popular lists Art of
-- Animation, latest lists Artist of the Week, and search covers every gallery section. Adapted from keiyoushi's
-- CharacterDesignReferences (Apache-2.0).

local U = Engines.util
local BASE = "https://characterdesignreferences.com"

local find, match, gsub = string.find, string.match, string.gsub
local sub = string.rawsub or string.sub

-- gallery sections: first collection, numbered collection prefix
local SECTIONS = {
	{"art-of-animation-1", "art-of-animation-"},
	{"artists-of-the-week", "artist-of-the-week-", artist = true},
	{"blog-interviews", "blog-interviews-", artist = true},
	{"winners1", "winners"},
	{"challengers-spotlights", nil},
}

local function H()
	return {Referer = BASE .. "/"}
end

local function sectionOf(collection)
	for _, s in ipairs(SECTIONS) do
		if collection == s[1] then
			return s
		end
		if s[2] and sub(collection, 1, #s[2]) == s[2] and match(sub(collection, #s[2] + 1), "^%d+$") then
			return s
		end
	end
	return nil
end

-- Squarespace's own resized copy; covers are uploaded at up to 2500 px
local function cover(url)
	if not url or url == "" then
		return nil
	end
	url = gsub(url, "%?.*$", "")
	return url .. "?format=750w"
end

local function title(s)
	return U.trim(Html.unescape(s or ""))
end

local p = U.newParser({id = "OTAKIO_CHARACTERDESIGNREFERENCES", name = "Character Design References", baseUrl = BASE,
	lang = "en", version = 1, engine = "native"}, {})

-- a page is the next numbered collection that has posts; password-protected or empty ones are skipped
local cursor = {}

local function section(dt, s, page)
	if page == 1 or not cursor[s[1]] then
		cursor[s[1]] = 1
	end
	for _ = 1, 4 do
		local n = cursor[s[1]]
		cursor[s[1]] = n + 1
		local coll = n == 1 and s[1] or (s[2] and (s[2] .. n))
		if not coll then
			break
		end
		local url, count = BASE .. "/" .. coll, 0
		for _ = 1, 3 do
			local doc = Http.getDocument(url, H())
			for _, art in ipairs(doc:select("article.hentry")) do
				local a = art:selectFirst("h1.entry-title a")
				if a then
					local img = art:selectFirst(".excerpt-thumb img")
					U.addManga(dt, p, title(a:text()), a:attr("abs:href"), cover(img and img:attr("data-image")))
					count = count + 1
				end
			end
			local nxt = doc:selectFirst("a#nextLink")
			if not nxt then
				break
			end
			url = nxt:attr("abs:href")
			coroutine.yield(false)
		end
		if count > 0 then
			dt.NoPages = s[2] == nil
			return
		end
	end
	dt.NoPages = true
end

function p:getPopularManga(page, dt)
	section(dt, SECTIONS[1], page)
end

function p:getLatestManga(page, dt)
	section(dt, SECTIONS[2], page)
end

local SEARCH_SIZE = 200

function p:searchManga(query, page, dt)
	local q = Http.encode(U.trim(Engines.decodeSearch(query)))
	local raw = Http.get(BASE .. "/api/search/GeneralSearch?q=" .. q .. "&p=" .. (page - 1) .. "&size=" .. SEARCH_SIZE,
		{Referer = BASE .. "/search", ["X-Requested-With"] = "XMLHttpRequest"})
	local res = Json.decode(raw or "") or {}
	for _, it in ipairs(res.items or {}) do
		local a, b = match(it.itemUrl or "", "^/([^/]+)/([^/]+)/?$")
		if a and sectionOf(a) then
			U.addManga(dt, p, title(it.title), BASE .. "/" .. a .. "/" .. b, cover(it.imageUrl))
		end
	end
	dt.NoPages = page * SEARCH_SIZE >= (tonumber(res.totalCount) or 0)
end

local function getItem(url)
	local raw = Http.get(url .. "?format=json", {Referer = url, ["X-Requested-With"] = "XMLHttpRequest"})
	local res = Json.decode(raw or "")
	return res and res.item or nil
end

local function hasClass(node, cls)
	return find(" " .. (node:attr("class") or "") .. " ", " " .. cls .. " ", 1, true) ~= nil
end

-- the closest ancestor with the class (the node itself excluded), or nil
local function closest(node, cls)
	local n = node:parentElement()
	while n do
		if hasClass(n, cls) then
			return n
		end
		n = n:parentElement()
	end
	return nil
end

local function inImageLayout(node)
	local n = node:parentElement()
	while n do
		if n:attr("data-definition-name") == "website.components.imageLayout" then
			return true
		end
		n = n:parentElement()
	end
	return false
end

-- gallery images and the single images that aren't linked banners, in page order; slideshows repeat a grid's
-- images or are promos
local function imageUrls(body)
	local out = {}
	for _, img in ipairs(Html.parse(body):select("img[data-image]")) do
		local gallery = closest(img, "sqs-block-gallery")
		local keep
		if gallery then
			keep = gallery:selectFirst(".sqs-gallery-block-slideshow") == nil
		else
			local blk = closest(img, "sqs-block")
			keep = inImageLayout(img) and blk ~= nil and blk:selectFirst("a[href]") == nil
		end
		if keep then
			out[#out + 1] = img:attr("data-image")
		end
	end
	return out
end

function p:getChapters(manga, dt)
	local url = U.absolute(BASE, manga.Link)
	local item = getItem(url)
	if not item then
		return
	end
	local coll = match(U.pathOf(url), "^/([^/]+)/")
	local s = coll and sectionOf(coll) or {}
	local body = Html.parse(item.body or "")
	-- first run of text blocks: credits and synopsis, artist details, interview opening, winners
	local desc, started = {}, false
	for _, blk in ipairs(body:select(".sqs-block-html, .sqs-block-gallery")) do
		if hasClass(blk, "sqs-block-html") then
			started = true
			local t = U.trim(blk:text())
			if t ~= "" then
				desc[#desc + 1] = t
			end
		elseif started then
			break
		end
	end
	local name = title(item.title)
	local genres = {}
	for _, t in ipairs(item.categories or {}) do genres[#genres + 1] = t end
	for _, t in ipairs(item.tags or {}) do genres[#genres + 1] = t end
	dt.Description = Engines.buildInfo({Author = s.artist and name or nil, Status = "Completed", Genres = genres},
		table.concat(desc, "\n\n"))
	if item.assetUrl and item.assetUrl ~= "" then
		manga.NewImageLink = Http.image(cover(item.assetUrl), BASE .. "/")
	end
	dt[#dt + 1] = {Name = "Gallery", Link = U.pathOf(url), Pages = {}, Manga = manga}
end

function p:prepareChapter(chapter, dt)
	local item = getItem(U.absolute(BASE, chapter.Link))
	for _, u in ipairs(item and imageUrls(item.body or "") or {}) do
		if u ~= "" then
			dt[#dt + 1] = u
		end
	end
end

function p:loadChapterPage(link, dt)
	dt.Link = Http.image(link, BASE .. "/")
end
