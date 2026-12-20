-- @id otakio.onlythebesthentai
-- @name Only The Best Hentai
-- @lang en
-- @version 1
-- @nsfw true
-- @baseUrl https://onlythebesthentai.com
-- Native Otakio extension: Only The Best Hentai, an adult English doujinshi blog (WordPress). Each post is one
-- gallery, read as a single chapter. Adapted from keiyoushi's OnlyTheBestHentai (Apache-2.0).

local U = Engines.util
local BASE = "https://onlythebesthentai.com"

local find, match, gsub = string.find, string.match, string.gsub
local sub = string.rawsub or string.sub

local function H()
	return {Referer = BASE .. "/"}
end

local p = U.newParser({id = "OTAKIO_ONLYTHEBESTHENTAI", name = "Only The Best Hentai", baseUrl = BASE, lang = "en",
	version = 1, engine = "native"}, {})

local function list(dt, url)
	local doc = Http.getDocument(url, H())
	for _, post in ipairs(doc:select("article.post")) do
		local a = post:selectFirst(".blog-entry-title a, .entry-title a")
		if a then
			local img = post:selectFirst(".nv-post-thumbnail-wrap img")
			local src = img and img:attr("abs:src") or ""
			local title = gsub(U.trim(a:text()), "%s*%[%d+%]%s*$", "")
			U.addManga(dt, p, title, a:attr("abs:href"), src ~= "" and src or nil)
		end
	end
	dt.NoPages = doc:selectFirst("a.next.page-numbers") == nil
end

function p:getPopularManga(page, dt)
	list(dt, BASE .. "/" .. (page > 1 and ("page/" .. page .. "/") or ""))
end

function p:getLatestManga(page, dt)
	p:getPopularManga(page, dt)
end

function p:searchManga(query, page, dt)
	local q = Http.encode(U.trim(Engines.decodeSearch(query)))
	list(dt, BASE .. "/?s=" .. q .. (page > 1 and ("&paged=" .. page) or ""))
end

-- returns the tag buttons of the info box whose label starts with the given word
local function tagGroup(doc, label)
	for _, box in ipairs(doc:select(".manga-tags-container")) do
		local l = box:selectFirst(".manga-tags-label")
		if l and find(U.trim(l:text()), label, 1, true) == 1 then
			local out = {}
			for _, b in ipairs(box:select(".tag-button")) do
				out[#out + 1] = U.trim(b:text())
			end
			return out, box
		end
	end
	return {}, nil
end

function p:getChapters(manga, dt)
	local url = U.absolute(BASE, manga.Link)
	local doc = Http.getDocument(url, H())
	local genres = tagGroup(doc, "Tags")
	local artists = tagGroup(doc, "Artist")
	local parodies = tagGroup(doc, "Parody")
	local chars = tagGroup(doc, "Characters")
	local _, pagesBox = tagGroup(doc, "Pages")
	local pages = pagesBox and gsub(pagesBox:text(), "%D", "") or ""
	local desc = {}
	if #parodies > 0 then desc[#desc + 1] = "Parody: " .. table.concat(parodies, ", ") end
	if #chars > 0 then desc[#desc + 1] = "Characters: " .. table.concat(chars, ", ") end
	if pages ~= "" then desc[#desc + 1] = "Pages: " .. pages end
	local info = doc:selectFirst(".manga-info p")
	if info then
		local t = U.trim(gsub(U.trim(info:text()), "^Description:", ""))
		if t ~= "" then desc[#desc + 1] = (#desc > 0 and "\n" or "") .. t end
	end
	dt.Description = Engines.buildInfo({Author = table.concat(artists, ", "), Status = "Completed", Genres = genres},
		table.concat(desc, "\n"))
	local cover = doc:selectFirst(".manga-box .manga-img img")
	if cover and cover:attr("abs:src") ~= "" then
		manga.NewImageLink = Http.image(cover:attr("abs:src"), BASE .. "/")
	end
	local pub = doc:selectFirst("meta[property=article:published_time]")
	dt[#dt + 1] = {Name = pages ~= "" and ("Chapter [" .. pages .. " pages]") or "Chapter", Link = U.pathOf(url),
		Date = pub and sub(pub:attr("content"), 1, 10) or nil, Pages = {}, Manga = manga}
end

-- picks the widest entry of a srcset, falling back to src
local function best(img)
	local set = img:attr("srcset") or ""
	local bestUrl, bestW = nil, -1
	for entry in string.gmatch(set, "[^,]+") do
		local u, w = match(entry, "^%s*(%S+)%s+(%d+)w")
		if u and tonumber(w) > bestW then
			bestUrl, bestW = u, tonumber(w)
		end
	end
	return bestUrl or img:attr("abs:src")
end

function p:prepareChapter(chapter, dt)
	local doc = Http.getDocument(U.absolute(BASE, chapter.Link), H())
	for _, img in ipairs(doc:select(".manga-gallery-wrapper figure.wp-block-image img")) do
		local src = best(img)
		if src and src ~= "" then
			dt[#dt + 1] = src
		end
	end
end

function p:loadChapterPage(link, dt)
	dt.Link = Http.image(link, BASE .. "/")
end
