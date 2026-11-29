# TODO

Work planned for `localize_web`. Design documents, when a task needs one, live under `plans/`; shipped changes are described in the [CHANGELOG](CHANGELOG.md).

## Open

* [ ] **Warn when two Gettext locales collapse into one locale id** — `de` and `de_CH` both resolve to `de-CH` when only `de-CH` is supported, so they share one route tag and the routes and helpers can translate with different Gettext locales. `Localize.Routes.locales_from_gettext/1` should warn at compile time when a backend's locales collapse. Raised in #27.

## Blocked

* [ ] **Stop handling locales as text** — rule 13: `Routes` lower-cases the locale id, language and territory for `#{locale}`/`#{language}`/`#{territory}` segments (`routes.ex` 1107–1113, 1172–1180), `Prefix` lower-cases the canonical id for the URL prefix (`prefix.ex` 710), and `PutLocale.locale_from_host/2` builds `"und-#{territory}"`. Both functions are in localize `main` (uncommitted, 2026-11-29): `prefix.ex` written/1 becomes `Localize.LanguageTag.url_segment(tag)`, the segments `url_segment(locale, :matched_locale_id | :language | :territory)` (each returns `{:ok, segment} | {:error, exception}`), and `locale_from_host` `Localize.validate_locale({:und, nil, territory, []})`. Blocked on `localize ~> 1.12`. Landed: `AcceptLanguage.tokenize/1` no longer lower-cases, helper names are stripped by the route's recorded Gettext locale, and the TLD is no longer upper-cased.

* [ ] **Rename `cldr_locale_id` for localize 1.12** — localize `main` (`112f44d4`) renames the tag field to `matched_locale_id` (the configured locale serving data) and adds `resolved_locale_id` (the locale itself); `LanguageTag.new/1` leaves `matched_locale_id` nil. Each of 43 uses in `lib` (10 files), 96 in `test` and 3 in guides is renamed by reading the site; `test/support/router.ex` reads it from `new!/1` and no longer compiles. Also compare `AcceptLanguage`'s `presented_locale/2` languages with `LanguageTag.requested_subtags/1` (a validated `und` holds `:en`); route `#{language}`/`#{territory}` segments stay maximized, as documented (`en` → `us`). Blocked on `localize ~> 1.12`.

* [ ] **Sort names by tailorings that touch accented letters** — the HTML helpers sort with `Collation.Options.from_locale/1` and `sort_key/2`, whose struct does not force normalization under a tailoring, so Swedish puts å before z and `de-u-co-phonebk` puts Oman before Österreich (wrong on hex 1.11.0 too). Fixed in localize `main` (uncommitted, 2026-11-29: `from_locale/1` now shares the `:locale` path), checked here; no change needed, then add Swedish and phonebook cases to `test/html/collation_order_test.exs`. Blocked on `localize ~> 1.12`.

* [ ] **Name a switcher's language in itself when it is not a supported locale** — `LanguageSwitcher` names `fa` "Persian" where `fa` is not in Localize's `:supported_locales`. Fixed in localize `main` (`88e46738`, no switcher change needed: `fa` loaded is named "فارسی"); blocked on `localize ~> 1.12`, then bump the requirement, test it, and document loading each listed language once with `Localize.Locale.load_and_store/1`. Mishka gap 30.

* [ ] **Set the Gettext locale without a catalogue** — `gettext_locale: :always` on `PutLocale`, `put_locale_from_session/2` and `Live.LocalePrefix` is written, with tests. Blocked on `localize ~> 1.12`, which carries the `gettext_locale_id/2` threshold fix (`ja` matched `de` at distance 80); passes against localize `main`. Mishka gap 25.

## Deferred

* [ ] **Call PutLocale's site lookups with a request** — `PutLocale` calls `:supported`, `:default` and `:from` functions with `(conn, options)` while `LocalePrefix` calls its functions with a `Localize.Routes.Request`, so a site writes each lookup twice. Decided 2026-11-29 for 2.0: call them with a `Request`; `{Module, function}` sources keep the `conn`. Until then the guides show the `Request.from_conn/1` adapter. Mishka gap 28.

* [ ] **Store only a chosen locale by default** — `Localize.Plug.PutSession` stores a locale from any source unless given `:from`, so an application gets the first-visit cookie until it opts out. Parked for 2.0: the new default breaks a LiveView in a live session that has not been given `Localize.Plug.live_session_locale/1`.

## Done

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
