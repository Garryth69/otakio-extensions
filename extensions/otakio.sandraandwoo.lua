-- @id otakio.sandraandwoo
-- @name Sandra and Woo
-- @lang all
-- @langs en,de
-- @version 1
-- @nsfw false
-- @baseUrl https://www.sandraandwoo.com
-- Native Otakio extension: Sandra and Woo / Sandra und Woo, the comedy webcomic by Oliver Knörzer and Powree,
-- in English and German. One strip per chapter. Adapted from keiyoushi's SandraAndWoo (Apache-2.0).

local U = Engines.util
local BASE = "https://www.sandraandwoo.com"
local COVER = BASE .. "/images/fanart/fanart-contest-2014/pictures/zheng-qu-01-color-corrected.jpg"

local SYNOPSIS = {
	en = "Sandra and Woo is a comedy comic strip featuring the 13-year-old girl Sandra North and her mischievous pet raccoon Woo. While most strips are just supposed to be funny or tell an exciting story, some also deal with more serious topics. We also want to show what growing up means for Sandra and her best friends in middle school, Cloud and Larisa. Another regular feature of the comic are Woo's trips to the forest to meet his furry friends Shadow (a fox) and Sid (a squirrel) and his love interest Lily.",
	de = "Sandra und Woo ist ein Comedy-Webcomic mit dem zwölfjährigen Mädchen Sandra North und ihrem Waschbären Woo in den Hauptrollen. Zwar sollen die meisten Strips einfach nur lustig oder gewitzt sein, gelegentlich werden aber auch ernste Themen wie die Missachtung von Menschenrechten in Burma oder die Zerstörung der Natur angesprochen. Wir wollen außerdem zeigen, was es für Sandra und ihre Schulfreunde Cloud und Larisa bedeutet, erwachsen zu werden. Nicht vergessen werden sollten außerdem Woos Ausflüge in den nahen Wald um dort seine tierischen Freunde Shadow, ein Fuchs, und Sid, ein Eichhörnchen, zu treffen."
}

local function build(lang, name, id, archive)
	local p = U.newParser({id = id, name = name, baseUrl = BASE, lang = lang, version = 1, engine = "native"}, {})

	-- the whole comic is one entry
	function p:getPopularManga(page, dt)
		if page == 1 then
			U.addManga(dt, p, name, BASE .. archive, COVER)
		end
		dt.NoPages = true
	end

	p.getLatestManga = p.getPopularManga

	function p:searchManga(query, page, dt)
		local q = string.lower(Engines.decodeSearch(query) or "")
		if page == 1 and (q == "" or string.find(string.lower(name), q, 1, true) or string.find("sandra woo", q, 1, true)) then
			U.addManga(dt, p, name, BASE .. archive, COVER)
		end
		dt.NoPages = true
	end

	function p:getChapters(manga, dt)
		dt.Description = Engines.buildInfo({Author = "Oliver Knörzer", Artist = "Powree", Genres = {"Comedy"}}, SYNOPSIS[lang])
		local doc = Http.getDocument(BASE .. archive, {Referer = BASE .. "/"})
		local links = doc:select("#column a[title^='Permanent Link']")
		-- the archive lists the newest strip first; Otakio stores them oldest first
		for i = #links, 1, -1 do
			local a = links[i]
			local href = a:attr("abs:href")
			local title = U.trim((string.gsub(a:attr("title"), "^Permanent Link:%s*", "")))
			if href ~= "" and title ~= "" then
				local y, m, d = string.match(href, "/(%d%d%d%d)/(%d%d)/(%d%d)/")
				dt[#dt + 1] = {Name = title, Link = U.pathOf(href, BASE), Date = y and (y .. "-" .. m .. "-" .. d) or nil, Pages = {}, Manga = manga}
			end
			if i % 200 == 0 then
				coroutine.yield(false) -- 1300+ strips: keep the screen moving
			end
		end
	end

	-- one strip per page
	function p:prepareChapter(chapter, dt)
		local doc = Http.getDocument(U.absolute(BASE, chapter.Link), {Referer = BASE .. "/"})
		local img = doc:selectFirst("#comic img")
		local src = img and img:attr("abs:src") or ""
		if src ~= "" then
			dt[#dt + 1] = src
		end
	end

	function p:loadChapterPage(link, dt)
		dt.Link = Http.image(link, BASE .. "/")
	end
	return p
end

build("en", "Sandra and Woo", "OTAKIO_SANDRAANDWOO_EN", "/archive/")
build("de", "Sandra und Woo", "OTAKIO_SANDRAANDWOO_DE", "/woode/archiv/")
