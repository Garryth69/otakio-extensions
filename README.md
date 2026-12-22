# Otakio Extensions

**Source extensions** for [Otakio](https://github.com/Garryth69/otakio), a manga reader for the PS Vita. The app ships
without any source: they are installed from this repository, inside the app.

## Using it on the Vita

- **First launch:** on the last setup screen, pick **Install recommended sources**. It adds this repository and installs
  Otakio's own sources for your languages.
- **Any time:**
  1. Open **Extensions** and press **Select** → **Add repository**.
  2. Type `Garryth69/otakio-extensions` and confirm.
  3. In the **Available** tab, switch language with **Start** and install sources with **X**.

The app checks this repository for updates at startup. When an extension gets a new version here, the app's **Updates**
tab offers it with one click.

## Legal notice

- **No content is hosted here.** Each extension is a script that, on the user's console, reads public pages of a
  third-party website, the way a browser would.
- This project has no affiliation with the listed websites, publishers or authors. Site names only identify where an
  extension reads from.
- Extensions only read the free content every visitor sees. Where a site's own check is passed by the browser on its
  own (a proof of work), an extension passes it the same way keiyoushi's extensions do. No extension solves captchas
  or Cloudflare challenges, logs in or unlocks paid content. Sites that require that are marked as down.
- **Removal requests:** see [REMOVAL.md](REMOVAL.md). Removed sources are listed in [REMOVED.md](REMOVED.md).
- Support the authors: buy official releases and use official services.

## Sources

| Language | Sources | 🟢 working |
|---|---:|---:|
| [Multi-language](SOURCES.md#multi-language) | 19 | 16 |
| [English](SOURCES.md#english) | 203 | 150 |
| [Portuguese (Brazil)](SOURCES.md#portuguese-brazil) | 49 | 32 |
| [Spanish](SOURCES.md#spanish) | 57 | 41 |
| [French](SOURCES.md#french) | 17 | 9 |
| [German](SOURCES.md#german) | 2 | 2 |
| [Italian](SOURCES.md#italian) | 13 | 10 |
| [Russian](SOURCES.md#russian) | 14 | 6 |
| [Japanese](SOURCES.md#japanese) | 9 | 7 |
| [Chinese](SOURCES.md#chinese) | 5 | 4 |
| **Total** | **389** | **278** |

**[Full list of sources, with site, status and type → SOURCES.md](SOURCES.md)**

The status comes from the daily automated check (`health.json`). On the Vita, each source's dot also adjusts itself
with use.

## Repository layout

| Path | Contents |
|---|---|
| `index.json` | catalog read by the app (id, name, language, version, file, status) |
| `extensions/` | published extensions, one `.lua` per source |
| `native/` | source code of the native extensions (sites with their own API or layout) |
| `patches/` | engine patches: fixes for a site theme's engine that installed apps download without an update (`patches` in `index.json`, see `tools/add_patch.py` in the app repository) |
| `SOURCES.md` | every source by language, with site, status and type (generated) |
| `health.json` | latest automated test result of each source, with `deadSince`/`lastOk` history |
| `removed.json`, `REMOVED.md` | sources taken out of the catalog, with date and reason |

### `index.json` format

```json
{
  "name": "Otakio Extensions", "format": 1, "minEngine": 1,
  "extensions": [
    {"id": "otakio.example", "name": "Example", "lang": "en", "version": 1, "nsfw": false,
      "engine": "native", "baseUrl": "https://example.com", "file": "extensions/otakio.example.lua",
      "origin": "otakio", "compat": "full", "health": "ok", "checked": "2026-11-03", "recommended": true}
  ]
}
```

`file` is relative to `index.json` (or `url`, absolute). The app reinstalls an extension when `version` goes up.
A multi-language extension (`"lang": "all"`) with one source per language can list them in `"langs": ["en", "es"]`
(native header `-- @langs en,es`): the app then shows it only under those languages.
Anyone can host their own repository in this format and add it in the app.

### How the extensions are made

Mihon/Tachiyomi extensions are Kotlin APKs for Android and don't run on the Vita. Otakio reimplements in Lua the
**themes** many sites share (Madara, MangaThemesia, Keyoapp, ZeistManga, FoolSlide, MangaCatalog, YiiManga,
VineTheme, HeanCms, Guya, PizzaReader, Grouple, GalleryAdults...). For those sites an extension is just a theme
configuration. Sites with their own structure have **native** extensions, hand-written in `native/`.

The catalog is generated, tested and pruned by tools in the app repository (`tools/gen_repo.py`,
`tools/probe_sources.py`, `tools/prune_repo.py`, `tools/gen_repo_readme.py`):
- keiyoushi-based sources follow keiyoushi: new domains, removals (removed there = removed here), new sources that
  pass a live test, and keiyoushi's fixes for sources that don't work here (kept only when a live test does better);
- other sources are removed after 90 days down in a row, unless their site only refuses the robot.

It all runs on its own: a daily health check (`health.yml`), a weekly sync with keiyoushi that commits to `main` but
holds back unusual removals for a person (`regen.yml`, history in `sync.json`), and a weekly status report in the
pinned *Catalog status* issue (`status.yml`).

## Credits

- **[keiyoushi/extensions-source](https://github.com/keiyoushi/extensions-source)** (Apache 2.0): the theme logic and the
  site list of the "keiyoushi theme" extensions were adapted from their Kotlin code.
- **[yuzono/tachiyomi-extensions](https://github.com/yuzono/tachiyomi-extensions)** and
  **[yuzono/cursed-manga-extensions](https://github.com/yuzono/cursed-manga-extensions)** (Apache 2.0): configurations of
  sites that use the same themes.
- **[Creckeryop/NOBORU-parsers](https://github.com/Creckeryop/NOBORU-parsers)**: the classic NOBORU parsers ("NOBORU
  parser") are downloaded straight from the original repository, not copied here.
- **The [Mihon](https://github.com/mihonapp/mihon)/Tachiyomi community**, for the extension and repository model.
- **Native extensions and Lua port:** Garryth69, with AI assistance (Claude, by Anthropic).

## License

[Apache 2.0](LICENSE). See [NOTICE.md](NOTICE.md) for third-party attributions.
