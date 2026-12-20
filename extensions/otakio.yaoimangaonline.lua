-- @id otakio.yaoimangaonline
-- @name Yaoi Manga Online
-- @lang all
-- @langs en,ja,zh,ko,es
-- @version 1
-- @nsfw true
-- @baseUrl https://yaoimangaonline.com
-- Native Otakio extension: Yaoi Manga Online, an adult yaoi manga blog (WordPress) with English, Japanese, Chinese,
-- Korean and Spanish tags. Adapted from keiyoushi's YaoiMangaOnline (Apache-2.0). Its plain search page sits behind a
-- Cloudflare check, so searches use the paged form the site also answers, as keiyoushi does.

local U = Engines.util
local BASE = "https://yaoimangaonline.com"

local find, match, gsub = string.find, string.match, string.gsub
local sub = string.rawsub or string.sub

local function H()
	return {Referer = BASE .. "/"}
end

local function isManga(post)
	local cls = " " .. (post:attr("class") or "") .. " "
	return not find(cls, " sticky ", 1, true) and not find(cls, " category-gay-movies ", 1, true) and
		not find(cls, " category-yaoi-anime ", 1, true)
end

local function build(lang, tag, name, id)
	local p = U.newParser({id = id, name = name, baseUrl = BASE, lang = lang, version = 1, engine = "native"}, {})

	local function list(dt, url)
		local doc = Http.getDocument(url, H())
		for _, post in ipairs(doc:select(".post")) do
			if isManga(post) then
				local a = post:selectFirst("div > a[title]")
				local img = a and a:selectFirst("img")
				if a then
					local src = img and gsub(img:attr("abs:src"), "%-%d+x%d+(%.%w+)$", "%1") or nil
					U.addManga(dt, p, U.trim(Html.unescape(a:attr("title"))), a:attr("abs:href"), src ~= "" and src or nil)
				end
			end
		end
		dt.NoPages = doc:selectFirst(".herald-pagination > .next") == nil
	end

	function p:getPopularManga(page, dt)
		list(dt, BASE .. "/tag/" .. tag .. "/" .. (page > 1 and ("page/" .. page .. "/") or ""))
	end

	function p:getLatestManga(page, dt)
		p:getPopularManga(page, dt)
	end

	function p:searchManga(query, page, dt)
		list(dt, BASE .. "/page/" .. page .. "/?s=" .. Http.encode(U.trim(Engines.decodeSearch(query))) .. "&tag=" .. tag)
	end

	function p:getChapters(manga, dt)
		local url = U.absolute(BASE, manga.Link)
		local doc = Http.getDocument(url, H())
		local genres, authors = {}, {}
		for _, a in ipairs(doc:select(".meta-category a, .meta-tags > a")) do
			local href = a:attr("href")
			if find(href, "/mangaka/", 1, true) then
				authors[#authors + 1] = U.trim(a:text())
			elseif not find(href, "/yaoi-webtoons/.", 1) then
				genres[#genres + 1] = U.trim(a:text())
			end
		end
		local desc = {}
		for _, para in ipairs(doc:select(".entry-content > p")) do
			if not para:selectFirst("img") then
				local t = U.trim(para:text())
				if t ~= "" and not find(t, "You need to login", 1, true) then
					desc[#desc + 1] = t
				end
			end
		end
		dt.Description = Engines.buildInfo({Author = table.concat(authors, ", "), Genres = genres}, table.concat(desc, "\n"))
		local og = doc:selectFirst("meta[property=og:image]")
		if og and og:attr("content") ~= "" then
			manga.NewImageLink = Http.image(og:attr("content"), BASE .. "/")
		end
		local pub = doc:selectFirst("meta[property=article:published_time]")
		local date = pub and sub(pub:attr("content"), 1, 10) or nil
		local toc = doc:select(".mpp-toc a")
		if #toc == 0 then
			dt[#dt + 1] = {Name = "Chapter", Link = U.pathOf(url), Date = date, Pages = {}, Manga = manga}
			return
		end
		-- the table of contents is in reading order
		for i, a in ipairs(toc) do
			dt[#dt + 1] = {Name = U.trim(a:text()), Link = U.pathOf(a:attr("abs:href")), Date = i == 1 and date or nil,
				Pages = {}, Manga = manga}
		end
	end

	function p:prepareChapter(chapter, dt)
		local doc = Http.getDocument(U.absolute(BASE, chapter.Link), H())
		for _, img in ipairs(doc:select(".entry-content img")) do
			local src = img:attr("abs:src")
			if src ~= "" then
				dt[#dt + 1] = src
			end
		end
	end

	function p:loadChapterPage(link, dt)
		dt.Link = Http.image(link, BASE .. "/")
	end

	return p
end

build("en", "english-yaoi", "Yaoi Manga Online", "OTAKIO_YAOIMANGAONLINE_EN")
build("ja", "japanese-yaoi", "Yaoi Manga Online (JA)", "OTAKIO_YAOIMANGAONLINE_JA")
build("zh", "chinese-yaoi", "Yaoi Manga Online (ZH)", "OTAKIO_YAOIMANGAONLINE_ZH")
build("ko", "korean", "Yaoi Manga Online (KO)", "OTAKIO_YAOIMANGAONLINE_KO")
build("es", "spanish", "Yaoi Manga Online (ES)", "OTAKIO_YAOIMANGAONLINE_ES")
