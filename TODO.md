# TODO

Work planned for `localize_web`. Design documents, when a task needs one, live under `plans/`; shipped changes are described in the [CHANGELOG](CHANGELOG.md).

## Open

* [ ] **Let `LocalePrefix` skip a request** — Mishka skips an address its redirect rules rewrote (`conn.private[:mishka_cms_rewrite]`) with a wrapper plug, since `LocalePrefix` acts on every request in its pipeline. A `:skip?` function of the request would let a site leave such requests alone. Raised in mishka-group/mishka_cms_core#201.

* [ ] **Take `PutLocale`'s `:gettext` from the request** — `:gettext` is a fixed list at `init/1`, but a CMS knows its backends only at runtime, so Mishka sets Gettext itself. Accept `{Module, function}` and `{Module, function, args}`, as `:supported` and `:default` do. Raised in mishka-group/mishka_cms_core#201.

* [ ] **Keep the order of an `Hreflang.alternates/2` list** — it sorts by tag, so Mishka puts the links back in the site's order; `LanguageSwitcher.links/2` already keeps the order of a list. Raised in mishka-group/mishka_cms_core#206.

## Deferred

* [ ] **Call PutLocale's site lookups with a request** — `PutLocale` calls `:supported`, `:default` and `:from` functions with `(conn, options)` while `LocalePrefix` calls its functions with a `Localize.Routes.Request`, so a site writes each lookup twice. Decided 2026-11-29 for 2.0: call them with a `Request`; `{Module, function}` sources keep the `conn`. Until then the guides show the `Request.from_conn/1` adapter. Mishka gap 28.

* [ ] **Store only a chosen locale by default** — `Localize.Plug.PutSession` stores a locale from any source unless given `:from`, so an application gets the first-visit cookie until it opts out. Parked for 2.0: the new default breaks a LiveView in a live session that has not been given `Localize.Plug.live_session_locale/1`.

## Done

* [x] **Never redirect off the site** — the separators at the start of a path, and after its prefix, are read as one `/`, so `/en/\evil.com` no longer answers `301` to `/\evil.com`. 2026-12-14, unreleased (1.7.2).

* [x] **Derive a year's months from `Month`'s `:year`** — without `:months`, the list is every month of `:year` by the calendar's own `months_in_year/1`, and `:year` defaults to the current year in the calendar. 2026-12-02, unreleased (1.7.0).

* [x] **Select helpers return an error for an attribute they cannot render** — a list, tuple, map or pid value, a numeric `id`, a bad `:prompt`, or a form or field of the wrong type, checked once in `Options.select/4` (rule 2). 2026-12-02, unreleased (1.7.0).

* [x] **Key the `*_links` maps by locale id atom** — the generated helpers and `VerifiedRoutes.hreflang_links/2` key by `matched_locale_id`; examples key locale-to-URL maps by atom. 2026-12-02, unreleased (1.7.0).

* [x] **Block form for functions and `if`** — 109 one-line `do:` sites converted through the formatter's AST, each file checked unchanged. 2026-12-02, unreleased (1.7.0).

* [x] **Template docs for the `Localize.HTML` delegates and the generated helpers** — every delegate doctested; the generated module documents its route helpers and `path/2`, `url/1`, `static_*`. 2026-12-02, unreleased (1.7.0).

* [x] **Warn when two Gettext locales collapse into one locale id** — `use Localize.Routes` warns once per router, naming the Gettext locales, the locale and the Gettext locale its routes use. 2026-12-01, unreleased (1.7.0). Raised in #27.

* [x] **Move to localize 1.12** — `{:localize, "~> 1.12"}`; tags are read by `matched_locale_id`, and a request naming no language is presented in the served language with its territory (`und-AU` → `en-AU`). 2026-11-29.

* [x] **Stop handling locales as text** — rule 13: prefixes and route segments are written with `LanguageTag.url_segment/2`, the TLD locale is built from subtags, ranges are kept as written and helper names stripped by Gettext locale. 2026-11-29.

* [x] **Sort names by tailorings that touch accented letters** — fixed by localize 1.12's `Options.from_locale/1`; a phonebook German case is tested (Swedish is not a test locale). 2026-11-29.

* [x] **Name a switcher's language in itself when it is not a supported locale** — localize 1.12 names a loaded `fa` "فارسی"; tested, and loading each listed language with `load_and_store/1` documented. Mishka gap 30. 2026-11-29.

* [x] **Set the Gettext locale without a catalogue** — `gettext_locale: :always`, passing on localize 1.12's `gettext_locale_id/2` threshold fix. Mishka gap 25. 2026-11-29.

* [x] **Build structs with their constructors, not literals** — rule 15: `struct!/2` and `exception/1` in `lib`, `Plug.Test.conn/2` and `struct!/2` in doctests and tests; `Request.from_conn/1`'s doctest now runs. 2026-11-29.

* [x] **Switcher order and extra fields** — `LanguageSwitcher.links/2` takes a list that keeps its order, of pairs or maps whose other keys come back in `:data`; the current entry is matched by validated tag, not string. Mishka gap 30. 2026-11-28, unreleased (1.7.0).

* [x] **Hreflang as data, tolerant of a bad entry** — `Hreflang.alternates/2` returns `{hreflang, url}` pairs; it and `links/2` take `invalid: :skip`, which logs and drops a bad entry; garbage input returns an error. Mishka gap 29. 2026-11-28, unreleased (1.7.0).

* [x] **`:from` per request** — `PutLocale` takes a `{M, f}` or `{M, f, args}` `:from` that returns the sources for the request, so a `:prefix_others` site sends no `vary`. Mishka gap 27. 2026-11-28, unreleased (1.7.0).

* [x] **`LocalePrefix` under `:prefix_all`** — `:unprefixed_locale` serves a page stored with no prefix where it stands; `:exists?` is asked of the default locale too and a page in neither is served in place; the plug goes in its own pipeline to leave `/admin` alone. Mishka gap 26. 2026-11-28, unreleased (1.7.0).

* [x] **Match locales as validated tags, never as strings** — `Routes.Prefix` matches prefixes and the default by canonical tag, and `PutLocale`'s session fast path compares tags. 2026-11-28, unreleased (1.7.0).

* [x] **Document the validated tag a `:supported` match returns** — the docs and the 1.5 CHANGELOG said the matched entry is returned; it is its validated tag, which is correct. Mishka gap 24. 2026-11-28, unreleased (1.7.0).

* [x] **Links to a route declared for a subset of locales** — `:locales` on `path_for/3`, `url_for/3` and `hreflang_links/2`; router helpers dispatch per action over the locales its routes were declared for. 2026-11-28, unreleased (1.6.0).

* [x] **Runtime locale routing** — `Localize.Routes.Prefix`, `Localize.Routes.locale_prefix/2`, `Localize.Plug.LocalePrefix`, `Localize.Live.LocalePrefix` and the runtime locale routing guide; design in [plans/runtime-locale-routing.md](plans/runtime-locale-routing.md). 2026-11-25.

* [x] **A `content-language` response header** — `PutLocale` takes `content_language: true`, which names the canonical tag of the locale it set; off by default. 2026-11-25, unreleased (1.5.0).

* [x] **A language switcher** — `Localize.HTML.LanguageSwitcher.links/2` and `language_switcher/1` from the hreflang map: names in their own language cased for a menu (`capitalization: :ui_list_or_menu`, localize 1.10), `lang`/`dir`, `aria-current`, current matched as the plugs match, collated in the current locale. 2026-11-25, unreleased (1.5.0).

* [x] **`lang` and `dir` for the document** — `Localize.HTML.Document.attributes/1`, `html/1` for the root layout and `live_locale/1`, which sets `<html lang dir>` with `Phoenix.LiveView.JS` when a page in another locale mounts in the same live session. Direction from `Localize.Locale.direction/1`. 2026-11-25, unreleased (1.5.0).

* [x] **Sort names with CLDR collation** — the currency, territory, locale, unit and subdivision helpers sort by `Localize.Collation` in the display locale (`Localize.HTML.Options.collate/3`, options resolved once per list), where four sorted by bytes and subdivisions by root collation. 2026-11-25, unreleased (1.5.0).

* [x] **A configurable session key** — `PutLocale` takes `:session_key`, which `PutSession`, `live_session_locale/1` and `get_session_key/1` follow; `put_locale_from_session/2` and `localize_live_session/3` take it too, so a site's pages and its admin keep two locales (mishka_cms_core's shape). 2026-11-25, unreleased (1.5.0).

* [x] **A language prefix on the path** — `PutLocale` takes a `:path_prefix` source, the first path segment when it names a supported locale exactly, for an optional prefix and catch-all routes (mishka_cms_core's `LanguagePlug` shape). 2026-11-25, unreleased (1.5.0).

* [x] **Supported locales known only at runtime** — `PutLocale` and `Plug.AcceptLanguage` take `:supported` (a list or a function of the request) and `AcceptLanguage.best_match/2` a list; the host source is now matched too. 2026-11-24, unreleased (1.5.0).

* [x] **A locale the application does not support is passed over** — `PutLocale` takes an identifier from the URL, a form, a cookie or the session only when it matches a supported locale, as `accept-language` did, so `?locale=tlh` no longer resolves to `und` nor `?locale=pt` to the first supported locale. Localize is right to answer for both when formatting; the fault was taking its answer as a match. 2026-11-17, v1.4.0.

* [x] **Store only a locale the visitor chose** — `Localize.Plug.PutSession` takes `:from`, `Localize.Plug.PutLocale.get_locale_source/1` says which source decided, and `Localize.Plug.live_session_locale/1` hands a connected LiveView the locale without the cookie. 2026-11-17, v1.4.0.

* [x] **Document `cache-control: private` on a response that writes the session** — in the `vary` section of the HTTP locale discovery guide, with the cost of keying on a raw `accept-language`. 2026-11-17, v1.4.0.

* [x] **`:vary` option on `PutLocale`** — `vary: false` turns the plug's `vary` header off, and the header is added in a line of its own without rewriting existing ones. 2026-11-17, v1.4.0.

* [x] **Drop the type checks in front of Localize calls that raise on the wrong type** — `localize ~> 1.4` is required and `Localize.HTML.Options.code/3` and the bindings check in `Localize.HTML.Message` are gone; Localize 1.4 returns `{:error, exception}` for a value of the wrong type. 2026-10-24, v1.3.0.

* [x] **Live navigation keeps the locale of the route** — `Localize.Routes.localize_live_session/3` puts each locale's live routes in their own live session, and a localized `live` route outside it warns at compile time. 2026-09-27, v1.2.0.

* [x] **URL locale wins by default** — `Localize.Plug.PutLocale` now checks `[:route, :path, :query, :session, :accept_language]` by default. 2026-09-27, v1.2.0.
