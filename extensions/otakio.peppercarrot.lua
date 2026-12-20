-- @id otakio.peppercarrot
-- @name Pepper&Carrot
-- @lang all
-- @langs ca,zh-Hans,de,en,es,fr,hr,ja,kw,lt,nl,nn,pt-BR,sl,tok,da,eo,fi,go,id,it,es-419,pl,ro,vi,fa,gd,nb,ru,hu,cs,jbo,ko,oc,fil,el,uk,sk,sv,br,lfn,ast,hg,la,sr,gb,ldn,bn,nrf,nds,ar,ta,tr,si,avk
-- @version 1
-- @nsfw false
-- @baseUrl https://www.peppercarrot.com
-- Native Otakio extension: Pepper&Carrot, David Revoy's free and open webcomic (CC BY 4.0), in every language
-- with at least five translated episodes. Adapted from keiyoushi's PepperCarrot (Apache-2.0).

local U = Engines.util
local BASE = "https://www.peppercarrot.com"
local COVER = BASE .. "/0_sources/0ther/artworks/low-res/2016-02-24_vertical-cover_remake_by-David-Revoy.jpg"

-- key: the site's language folder; lang: the ISO code Otakio files the source under; native: the language's own name
local function build(key, lang, native)
	local name = "Pepper&Carrot (" .. native .. ")"
	local id = "OTAKIO_PEPPERCARROT_" .. string.upper(key)
	local p = U.newParser({id = id, name = name, baseUrl = BASE, lang = lang, version = 1, engine = "native"}, {})
	local listUrl = BASE .. "/" .. key .. "/webcomics/peppercarrot.html"

	function p:getPopularManga(page, dt)
		if page == 1 then
			U.addManga(dt, p, "Pepper&Carrot", listUrl, COVER)
		end
		dt.NoPages = true
	end

	p.getLatestManga = p.getPopularManga

	function p:searchManga(query, page, dt)
		local q = string.lower(Engines.decodeSearch(query) or "")
		if page == 1 and (q == "" or string.find("pepper&carrot pepper and carrot", q, 1, true)) then
			U.addManga(dt, p, "Pepper&Carrot", listUrl, COVER)
		end
		dt.NoPages = true
	end

	-- only the episodes translated to this language (the others link to another language)
	function p:getChapters(manga, dt)
		dt.Description = Engines.buildInfo({Author = "David Revoy", Genres = {"Fantasy", "Comedy"}},
			"Pepper&Carrot: a young witch and her cat, in a world of magic and potions. Free and open webcomic (CC BY 4.0).")
		local doc = Http.getDocument(listUrl, {Referer = BASE .. "/"})
		local figures = doc:select("figure.translated")
		for i = #figures, 1, -1 do
			local f = figures[i]
			local a = f:selectFirst("figcaption a") or f:selectFirst("a")
			local href = a and a:attr("abs:href") or ""
			if href ~= "" then
				local caption = f:selectFirst("figcaption .caption-smaller")
				local date = caption and string.match(caption:text(), "(%d%d%d%d%-%d%d%-%d%d)")
				dt[#dt + 1] = {Name = U.trim(a:text()), Link = U.pathOf(href, BASE), Date = date, Pages = {}, Manga = manga}
			end
		end
	end

	function p:prepareChapter(chapter, dt)
		local doc = Http.getDocument(U.absolute(BASE, chapter.Link), {Referer = BASE .. "/"})
		for _, img in ipairs(doc:select(".webcomic-page img")) do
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

build("ca", "ca", "Català")
build("cn", "zh-Hans", "中文")
build("de", "de", "Deutsch")
build("en", "en", "English")
build("es", "es", "Español")
build("fr", "fr", "Français")
build("hr", "hr", "Hrvatski")
build("ja", "ja", "日本語")
build("kw", "kw", "Kernewek")
build("lt", "lt", "Lietuvių")
build("nl", "nl", "Nederlands")
build("nn", "nn", "Norsk (nynorsk)")
build("pt", "pt-BR", "Português (Brasil)")
build("sl", "sl", "Slovenščina")
build("tp", "tok", "toki pona")
build("da", "da", "Dansk")
build("eo", "eo", "Esperanto")
build("fi", "fi", "Suomi")
build("go", "go", "Galo")
build("id", "id", "Bahasa Indonesia")
build("it", "it", "Italiano")
build("mx", "es-419", "Español mexicano")
build("pl", "pl", "Polski")
build("ro", "ro", "Română")
build("vi", "vi", "Tiếng Việt")
build("fa", "fa", "فارسی")
build("gd", "gd", "Gàidhlig")
build("no", "nb", "Norsk (bokmål)")
build("ru", "ru", "Русский")
build("hu", "hu", "Magyar")
build("cs", "cs", "Čeština")
build("jb", "jbo", "la .lojban.")
build("kr", "ko", "한국어 (한글)")
build("oc", "oc", "Occitan lengadocian")
build("ph", "fil", "Filipino")
build("el", "el", "Ελληνικά")
build("uk", "uk", "Українська")
build("sk", "sk", "Slovenčina")
build("sv", "sv", "Svenska")
build("br", "br", "Brezhoneg")
build("lf", "lfn", "Lingua Franca Nova")
build("at", "ast", "Asturianu")
build("hg", "hg", "Hinglish")
build("la", "la", "Latina")
build("sr", "sr", "Српски")
build("gb", "gb", "Globasa")
build("ld", "ldn", "Láadan")
build("ls", "es-419", "Español Latino")
build("bn", "bn", "বাংলা")
build("ga", "oc", "Occitan gascon")
build("nm", "nrf", "Normaund")
build("ns", "nds", "Plattdüütsch")
build("ar", "ar", "العربية")
build("ta", "ta", "தமிழ்")
build("tr", "tr", "Türkçe")
build("si", "si", "සිංහල")
build("kh", "ko", "韓國語 (漢文混用)")
build("kt", "avk", "Kotava")
