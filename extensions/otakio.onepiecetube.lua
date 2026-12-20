-- @id otakio.onepiecetube
-- @name OnePiece-Tube
-- @lang de
-- @version 1
-- @nsfw false
-- @baseUrl https://onepiece.tube
-- Native Otakio extension: OnePiece-Tube, the German One Piece fan site (chapters, specials, spin-offs).
-- Every list page carries its data as JSON in window.__data. Adapted from keiyoushi's OnePieceTube (Apache-2.0).

local U = Engines.util
local BASE = "https://onepiece.tube"
local SUFFIX = "-mangaliste"
local SPIN_OFF = "spin-off"
-- the same, escaped for Lua patterns
local SUFFIX_PAT, SPIN_OFF_PAT = "%-mangaliste", "spin%-off"
local LANGS = {jp = "Japanisch", eng = "Englisch"}

local p = U.newParser({id = "OTAKIO_ONEPIECETUBE", name = "OnePiece-Tube", baseUrl = BASE, lang = "de", version = 1, engine = "native"}, {})

local function str(v)
	return type(v) == "string" and v ~= "" and v or nil
end

-- the page's window.__data object, and the page itself
local function pageData(url)
	local body = Http.get(url, {Referer = BASE .. "/"})
	if type(body) ~= "string" then
		return nil, ""
	end
	local json = string.match(body, "window%.__data%s*=%s*(.-)</script>")
	json = json and string.gsub(json, "[%s;]+$", "")
	local data = json and Json.decode(json, 4000)
	return type(data) == "table" and data or nil, body
end

-- the spin-off list holds several series: /manga/spin-off/<series>/<number>/<page>
local function seriesOf(href)
	return str(href) and string.match(href, "/manga/" .. SPIN_OFF_PAT .. "/([^/]+)/") or nil
end

-- one entry per list of the site's menu, the spin-off list split by series
local function lists(dt, query)
	local data, body = pageData(BASE .. "/manga/" .. SPIN_OFF .. SUFFIX)
	if not data then
		return
	end
	local q = query and query ~= "" and string.lower(query) or nil
	local function add(title, path)
		if not q or string.find(string.lower(title), q, 1, true) then
			U.addManga(dt, p, title, BASE .. path)
		end
	end
	local seen = {}
	for slug, inner in string.gmatch(body, 'class="dropdown%-item[^"]*"%s+href="[^"]-/manga/([%w%-]+)' .. SUFFIX_PAT .. '">(.-)</a>') do
		local label = U.trim((string.gsub(inner, "<[^>]+>", " ")))
		if not seen[slug] and label ~= "" then
			seen[slug] = true
			if slug == SPIN_OFF then
				for _, special in ipairs(type(data.specials) == "table" and data.specials or {}) do
					local series
					for _, e in ipairs(type(data.entries) == "table" and data.entries or {}) do
						if e.specials_id == special.id then
							series = seriesOf(e.href)
							break
						end
					end
					if series and str(special.name) then
						add(U.trim(special.name), "/manga/" .. SPIN_OFF .. SUFFIX .. "?series=" .. series)
					end
				end
			else
				add("One Piece " .. U.trim(label), "/manga/" .. slug .. SUFFIX)
			end
		end
	end
end

-- the site has no list of updates and its menu fits in one page
function p:getPopularManga(page, dt)
	if page == 1 then
		lists(dt)
	end
	dt.NoPages = true
end

p.getLatestManga = p.getPopularManga

function p:searchManga(query, page, dt)
	if page == 1 then
		lists(dt, Engines.decodeSearch(query))
	end
	dt.NoPages = true
end

local function chapterName(e)
	local name = tostring(e.number)
	if str(e.name) and e.name ~= "-" then
		name = name .. " - " .. e.name
	end
	if str(e.lang) and e.lang ~= "ger" then
		name = name .. " (" .. (LANGS[e.lang] or e.lang) .. ")"
	end
	return name
end

-- details and chapters are on the list page, which also lists entries that have no pages yet
function p:getChapters(manga, dt)
	local link = manga.Link or ""
	local path = string.match(link, "^[^?#]+") or link
	local series = string.match(link, "[?&]series=([%w%-]+)")
	local data, body = pageData(U.absolute(BASE, path))
	if not data then
		return
	end
	local entries = {}
	for _, e in ipairs(type(data.entries) == "table" and data.entries or {}) do
		if e.is_available == true and str(e.href) and (not series or seriesOf(e.href) == series) then
			entries[#entries + 1] = e
		end
	end
	-- the spin-off list describes each series in its own paragraph
	local category = type(data.category) == "table" and data.category or {}
	local html = str(category.description) or ""
	if series then
		for part in string.gmatch(html, "[^\226\151\143]+") do -- split at "●"
			if string.find(part, "<b>" .. (manga.Name or "") .. "</b>", 1, true) then
				html = part
				break
			end
		end
	end
	local text = U.trim((string.gsub(string.gsub(html, "<br%s*/?>", "\n"), "<[^>]+>", "")))
	local status = string.match(body, "Status%s*</h6>%s*<p[^>]*>%s*([^<]-)%s*</p>")
	dt.Description = Engines.buildInfo({Status = status == "laufend" and "Laufend" or status}, text)
	-- the site has no covers: the first page of the oldest entry stands in
	local oldest = entries[#entries]
	if oldest and (manga.ImageLink == nil or manga.ImageLink == "") then
		local reader = pageData(oldest.href)
		local pages = type(reader) == "table" and type(reader.chapter) == "table" and reader.chapter.pages
		if type(pages) == "table" and type(pages[1]) == "table" and str(pages[1].url) then
			manga.NewImageLink = Http.image(pages[1].url, BASE .. "/")
		end
	end
	-- the site lists the newest entry first; Otakio stores them oldest first
	for i = #entries, 1, -1 do
		local e = entries[i]
		local d, m, y = string.match(e.date or "", "^(%d%d)%.(%d%d)%.(%d%d%d%d)$")
		dt[#dt + 1] = {Name = chapterName(e), Link = U.pathOf(e.href, BASE), Date = d and (y .. "-" .. m .. "-" .. d) or nil, Pages = {}, Manga = manga}
	end
end

-- an entry that is no longer available only shows a notice
function p:prepareChapter(chapter, dt)
	local reader = pageData(U.absolute(BASE, chapter.Link))
	local pages = type(reader) == "table" and type(reader.chapter) == "table" and reader.chapter.pages
	for _, page in ipairs(type(pages) == "table" and pages or {}) do
		if type(page) == "table" and str(page.url) then
			dt[#dt + 1] = page.url
		end
	end
end

function p:loadChapterPage(link, dt)
	dt.Link = Http.image(link, BASE .. "/")
end
