# Changelog

All notable changes to this project will be documented in this file. This project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.9.0] — Unreleased

### Removed

* Support for Erlang/OTP 26: Localize Web now requires OTP 27 or later, on Elixir 1.17 or later, as Localize 1.19 does.

## [1.8.0] — 2026-12-14

### Added

* `Localize.Plug.LocalePrefix` and its live hook take `:skip?`, a function of the request that returns `true` for a request they leave alone, such as an address the application's own redirect rules rewrote.

* `Localize.Plug.PutLocale` takes a `{Module, function}` or `{Module, function, args}` `:gettext`, called with the `conn` and options, which returns the Gettext backends for the request, for an application whose backends are known only at runtime.

* `Localize.HTML.Hreflang.alternates/2` and `links/2` take a list of `{locale, url}` pairs and keep its order, as `LanguageSwitcher.links/2` does; a map is still sorted by tag.

### Fixed

* `Localize.Routes.Prefix.target/3`, `Localize.Plug.LocalePrefix` and its live hook no longer redirect off the site: `/en/\evil.com`, and `/en//evil.com` on a live navigation, answered `301` to `/\evil.com` or `//evil.com`, which a browser follows to another host. The separators at the start of a path, and after its prefix, are now read as one `/`, in `path/3` too.

## [1.7.1] — 2026-12-14

### Fixed

* `Localize.Routes.Prefix.target/3`, `Localize.Plug.LocalePrefix` and its live hook redirect a locale prefix written another way (`/AR/about`, `/zh_hant/about`) to the canonical one with a `301`, where they served the page at every such address. An application whose links write `/en-GB/` now gets one redirect to `/en-gb/`.

## [1.7.0] — 2026-12-07

### Breaking changes

* The generated `*_links` route helpers key their map by locale id atom (`%{en: url, "it-CH": url}`), where they used strings (`%{"en" => url}`).

### Added

* `Localize.Plug.PutLocale`, `Localize.Plug.put_locale_from_session/2` and `Localize.Live.LocalePrefix` take `gettext_locale: :always`, which sets a locale with no Gettext catalogue as its canonical tag instead of leaving the Gettext locale alone and warning.

* `Localize.Routes.Prefix.target/3`, `Localize.Plug.LocalePrefix` and its live hook take `:unprefixed_locale`, which under `:prefix_all` serves a page stored with no prefix where it stands, in its locale.

* `Localize.Plug.PutLocale` takes a `{Module, function}` or `{Module, function, args}` `:from`, called with the `conn` and options, which returns the sources for the request, so a `:prefix_others` site reads `[:path_prefix]` and sends no `vary`.

* `Localize.HTML.Hreflang.alternates/2` returns the validated `hreflang` set as `{hreflang, url}` pairs, and it and `links/2` take `invalid: :skip`, which logs and leaves out an entry that is not valid instead of failing the set.

* `Localize.HTML.LanguageSwitcher.links/2` and `language_switcher/1` take a list, which keeps its order, of `{locale, url}` pairs or maps whose other keys come back in each entry's new `:data`.

* `use Localize.Routes` warns at compile time when two of the backend's Gettext locales resolve to one locale (`it` and `it_CH` to `it-CH`), which share its routes, translated with one of them.

### Changed

* Requires Localize 1.12, and reads a locale's configured locale from its `matched_locale_id`, Localize's new name for `cldr_locale_id`.

* `Localize.Plug.PutLocale.locale_from_host/2` returns the territory's likely language with the territory (`example.au` gives `en-AU`, where it gave `und-AU`), and `Localize.AcceptLanguage.best_match/2` presents a tag that names no language the same way.

* `Localize.HTML.Month` takes its month names from `Localize.Calendar.months/2` and its calendar check from `Localize.Calendar.validate_calendar/1`, so a calendar module without `info/0` returns `Localize.UnknownCalendarError` instead of Gregorian names.

* `Localize.HTML.Month` lists every month of `:year` in `:calendar` when `:months` is not given, as the calendar's `months_in_year/1` counts them, so a Hebrew leap year has thirteen; `:year` defaults to the current year in that calendar.

* `Localize.AcceptLanguage.tokenize/1` returns each language range as the header wrote it (`"en-US"`, not `"en-us"`), and reads a weight whose name is `Q`.

* `Localize.Routes.Prefix`, and so the `:path_prefix` source and the locale prefix plug and hook, match a prefix as a validated language tag rather than a lower-cased string: an alias such as `/fra` names `fr`, and a `:supported` entry that names no locale is skipped.

* Under `:prefix_all`, `:exists?` is asked of the default locale too, and a page in neither it nor the visitor's locale is served where it stands rather than redirected to a missing page. The guide shows the plug in its own pipeline, so `/admin` is not sent to `/fr/admin`.

### Fixed

* The package compiles in an application without `phoenix_live_view` or `phoenix`. Since 1.5.0 `Localize.HTML.Document` and `Localize.HTML.LanguageSwitcher` failed to compile there, at a `use Phoenix.Component` in a branch that is not taken.

* The HTML helpers sort names by a tailoring that reorders accented letters, such as `de-u-co-phonebk` and Swedish, which Localize 1.11 ignored for them.

* `Localize.HTML.LanguageSwitcher` names a language that is not a supported locale in itself once its data is downloaded and loaded with `Localize.Locale.load_and_store/1`: `fa` is "فارسی", not "Persian".

* `Localize.HTML.Hreflang.links/2` returns an error for a value that is not a map, options that are not a keyword list, and a locale or URL that is not a string, where it raised.

* `Localize.Plug.PutLocale` raises an `ArgumentError` for a `:from` that is neither a list of sources nor a function, where it raised a `FunctionClauseError`.

* The `:supported` documentation of `Localize.AcceptLanguage.best_match/2`, `Localize.Plug.PutLocale` and `Localize.Plug.AcceptLanguage` said the entry that matched is returned; it is that entry's validated language tag, as the code has always returned.

* The `select/3` specs of the HTML helpers accept an atom form name and `:prompt`, which Dialyzer refused in a caller, and the package no longer ships the test suite's Gettext catalogues.

* The HTML `select/3` helpers return an error for a form, a field or an attribute option that `phoenix_html` cannot render, such as a list value, where they raised.

* The generated `*_links` helpers leave out a route of the same name and bindings that is not localized, where they returned an `:error` key holding an exception.

* `localize/1` refuses a verb route with no plug options, such as `get "/columns/:page", PageController`, with a `CompileError` as Phoenix does, where it made a route whose plug options were the locale's route options.

## [1.6.0] — 2026-11-28

### Added

* `path_for/3`, `url_for/3` and `hreflang_links/2` in `Localize.VerifiedRoutes` take `:locales`, the list a route is declared for with `localize [:en, :fr]`; any other locale gets the default locale's route.

### Changed

* `Localize.AcceptLanguage` and `Localize.Plug.PutLocale` accept a locale by Localize's own threshold, `Localize.LanguageTag.default_distance/0`, as `Localize.validate_locale/1` and ICU do, where they took any match within 79: a locale in another script, such as `zh-TW` against `zh-Hans`, is no longer a match. Requires `localize ~> 1.11`.

### Fixed

* A router helper for a route declared for some locales raised for a locale outside the list, and now gives it the default locale's route; `page_path(conn, :show, 1)` no longer reads `1` as params in such a locale.

## [1.5.0] — 2026-11-26

### Added

* `Localize.Plug.PutLocale` and `Localize.Plug.AcceptLanguage` take a `:supported` option: a list of locales, or a `{Module, function}` called with the `conn`, for an application whose locales are known only at runtime. Every source is matched against it and the locale is the validated language tag of the entry that matched.

* `Localize.AcceptLanguage.best_match/2` takes a `:supported` list and returns the validated language tag of the entry that matched.

* `Localize.HTML.LanguageSwitcher` renders links to a page in each of its languages, each named in itself and cased for a menu, with `lang`, `dir` and `aria-current`; `links/2` returns the entries for markup of your own. Requires `localize ~> 1.10`.

* `Localize.HTML.Document` gives a page's `lang` and `dir` for its locale, from CLDR script data: `attributes/1`, an `html/1` component for the root layout, and `live_locale/1`, which updates `<html lang dir>` on a live navigation to another locale. Requires `localize ~> 1.10`.

* `Localize.Plug.PutLocale` takes a `:content_language` option: `true` puts a `content-language` header naming the canonical tag of the locale it set. The default is `false`.

* `Localize.Plug.PutLocale` takes a `:session_key` option, which `Localize.Plug.PutSession`, `Localize.Plug.live_session_locale/1` and `Localize.Plug.PutLocale.get_session_key/1` follow, so two pipelines keep two locales apart. `Localize.Plug.put_locale_from_session/2` and `Localize.Routes.localize_live_session/3` take the same option.

* `Localize.Plug.PutLocale` takes a `:path_prefix` source: the first segment of the path, when it names a supported locale exactly. It serves addresses whose language prefix is optional, such as `/about` beside `/fr/about`, and catch-all routes.

* `Localize.Routes.Prefix` holds the rules of a locale prefix as functions of a path: `split/2` reads it, `path/3` builds a path's address in a locale, `target/3` decides whether a request is served or redirected, and `localized_path/3` gives a verified route's address in the request's locale for a template. All take a `:prefix_others` or `:prefix_all` URL mode.

* `Localize.Routes.locale_prefix/2` declares a block's routes as written and under `/:locale`, so a LiveView connects, patches and navigates live between `/about` and `/fr/about`. A route with a dynamic first segment is refused, and a later route the copies would shadow is warned of, at compile time.

* `Localize.Plug.LocalePrefix` applies a URL mode after `Localize.Plug.PutLocale`: a `301` from the default locale's prefix or a `302` to the visitor's locale, and a `404` for a locale parameter naming no supported locale. Its mode, default, supported locales and `:exists?` test may be functions of a `Localize.Routes.Request`.

* `Localize.Live.LocalePrefix` makes the same decision on each live navigation, from the settings `session/1` signs into the page, and puts them on the socket for `Localize.Routes.Prefix.localized_path/3` and `get_settings/1`. The runtime locale routing guide shows the pieces together.

### Changed

* The select helpers for currencies, territories, locales and units sort by `Localize.Collation` in the display locale, as subdivisions did with root collation; they sorted by UTF-8 bytes, which put "Ägypten" after "Simbabwe". Tailored locales such as `ja` and `zh` sort quickly from Localize 1.10.

### Fixed

* `Localize.Plug.PutLocale` takes the locale of a host's territory only when it matches a supported locale, as it does for an identifier in the request. `example.br` where Portuguese is not supported resolved to a Portuguese tag carrying the first supported locale's data.

## [1.4.0] — 2026-11-18

### Added

* `Localize.Plug.PutLocale` takes a `:vary` option. `vary: false` stops the plug adding a `vary` header, for an application that declares how its responses vary itself; the default is `true`.

* `Localize.Plug.PutSession` takes a `:from` option naming the sources whose locale is stored, so `from: [:route, :path, :query, :body]` stores a locale the visitor chose and not one inferred from `accept-language`. A first visit then sets no cookie; the default, `:all`, stores every locale as before.

* `Localize.Plug.PutLocale.get_locale_source/1` returns the source that decided the locale of a request, such as `:query` or `:accept_language`, or `:default`.

* `Localize.Plug.live_session_locale/1` is given as the `:session` of a `live_session`, and hands a connected LiveView the locale the plug resolved without writing it to the session cookie.

* `Localize.Plug.PutSession.stored?/1` says whether the plug wrote the locale to the session for a request, so an application can send `cache-control: private` on the response that sets the session cookie.

### Changed

* `Localize.Plug.PutLocale` adds its `vary` fields in a header line of its own, and no longer reads or rewrites a `vary` line already on the response. A response that already had one now carries two lines, which a recipient combines.

### Fixed

* `Localize.Plug.PutLocale` takes a locale from the URL, a form, a cookie or the session only when it matches a supported locale, as it already did for `accept-language`. `?locale=pt` where Portuguese is not supported, or `?locale=tlh`, is passed over and the next source decides, where it resolved to the first supported locale or to the root locale `und`.

## [1.3.1] — 2026-10-30

### Fixed

* `Localize.Routes.localize_live_session/3` puts the route's locale into the live session, so a LiveView mounts in the locale of its route when the Gettext locale differs from the locale id: Gettext `it` serving `it-CH` mounted in `it`. The route tags are built from each locale id, so `~q`, `path_for/2`, `url_for/2` and the helpers carry the same tag as the route. Thanks to @rubas for the PR (#27).

## [1.3.0] — 2026-10-24

### Breaking changes

* Requires `localize ~> 1.4`. Localize 1.4 returns `{:error, exception}` for a value of the wrong type, so the type checks `localize_web` carried ahead of its validators are removed; an invalid currency or territory is now reported as Localize reports it, `Localize.UnknownCurrencyError` or `Localize.UnknownTerritoryError`, where it was `Localize.InvalidValueError`.

* `Localize.Routes.LocalizedHelpers.hreflang_links/1` returns `{:ok, safe}` or `{:error, exception}` rather than the rendered HTML, and no longer emits an annotation it cannot validate. A locale that does not resolve returns `Localize.InvalidLocaleError` and a URL that is not fully qualified returns `Localize.RelativeUrlError`; search engines ignore both silently, so the site appeared not to declare the variant at all.

### Added

* `Localize.HTML.Hreflang.links/2` renders `rel="alternate"` `hreflang` annotations from a map of locale to URL, validating each locale and rendering it in canonical BCP 47 form, so `"es_MX"` becomes `"es-MX"`. The key `"x-default"` designates the fallback variant and is emitted as supplied.

* `hreflang_links/2` in `Localize.VerifiedRoutes` renders the annotation set for a route across every configured locale, so verified routes have the same support the generated helpers had.

### Changed

* A `Localize.LanguageTag` given to `path_for/2`, `url_for/2` or `~q`, or found by the `:route` source of `Localize.Plug.PutLocale`, is used as it stands rather than validated again, so a tag whose locale has no routes takes the default locale's. Build tags with `Localize.validate_locale/1`.

### Fixed

* `Localize.HTML.Locale` names each locale in its option list on Localize 1.4, where every option showed its code: its default `:prefer` was `:default`, which Localize 1.4 rejects.

## [1.2.0] — 2026-09-27

### Breaking changes

* `Localize.Plug.PutLocale` now checks `[:route, :path, :query, :session, :accept_language]` by default, so a locale in the URL wins. The previous default put `:session` and `:accept_language` first, and a URL locale never took effect in a browser; pass `:from` to restore it. Closes #25.

* `Localize.HTML.Message.render_to_safe/3` returns `{:error, exception}` for a message it cannot render, where it raised. The `<.message>` component and `Localize.HTML.t/2` log a warning and render the escaped source, or the children of an unknown markup tag, rather than raising.

* `Localize.HTML.Month` returns `{:error, %Localize.UnknownCalendarError{}}` for a `:calendar` that is not a calendar module, such as the CLDR type `:hebrew`, and an error for an unknown `:style`, where both were silently rendered as Gregorian `:wide` names.

* `Localize.HTML.Locale` lists the locales configured for Localize (`Localize.supported_locales/0`) by default, rather than every CLDR locale. Pass `:locales` to list others.

### Added

* `Localize.Routes.localize_live_session/3` defines one live session per locale, so a live navigation to another locale reloads the page in that locale rather than keeping the old one. A localized `live` route outside it now warns at compile time. Closes #24.

* `Localize.Plug.PutLocale` sets a `vary` header for each request header it read to find the locale (`accept-language`, and `cookie` for `:session` and `:cookie`), so a shared cache stores one response per language. Thanks to @rubas for the PR (#21).

### Fixed

* The select helpers in `Localize.HTML` return `{:error, exception}` for any invalid option — a bad `:locale`, `:selected`, list, `:style`, `:collator` or `:mapper`, or options that are not a keyword list — where 201 such inputs raised. `Localize.HTML.Territory` no longer raises with its default options.

* `Localize.AcceptLanguage`, `Localize.Plug.put_locale_from_session/2`, the `get_locale/1` functions, `locale_from_host/1` and `hreflang_links/1` return an error or `nil` for input of the wrong type, and the LiveView `on_mount` examples no longer match on a result a first visit cannot produce.

* `Localize.AcceptLanguage.best_match/1` skips a tag that matches no supported locale and tries the next one. It previously returned the requested language carrying the first supported locale's data, so `es-ES,fr-CH;q=0.9` served the first supported locale rather than French. Thanks to @rubas for the PR (#19).

* `~q`, `path_for/2`, `url_for/2` and the localized helpers render the default locale's route for a locale without localized routes, or an invalid one, where they raised. `path_for/2` and `url_for/2` also accept a string or `Localize.LanguageTag`. Thanks to @rubas for the PR (#22).

* `~q` translates only the literal path, not a path inside the query string or a string literal inside `#{...}` code. Thanks to @rubas for the PR (#17).

* Nested resources are translated when their parent `resources` has options such as `only:`, and a localized route accepts a module attribute as its `private:` option. Thanks to @rubas for the PRs (#18, #26).

* `Localize.Plug.put_locale_from_session/2` returns a `Localize.Plug.NoSessionLocaleError` for an empty session, where it returned a tuple, and the `PutSession` example no longer passes the removed `:apps` option. Thanks to @rubas for the PRs (#20, #23).

## [1.1.0] — 2026-08-11

### Added

* `Localize.HTML.Subdivision` generates `<select>` tags and option lists for the subdivisions of a territory — US states, Canadian provinces, French departments — localized and sorted with `Localize.Collation`. CLDR writes a subdivision code as its territory plus the ISO 3166-2 code, so `:usca` becomes an option value of `"ca"`; pass `full_codes: true` to keep the CLDR form.

### Fixed

* `Localize.HTML.Currency.select/3`, `Localize.HTML.Locale.select/3`, `Localize.HTML.Territory.select/3` and `Localize.Plug.put_locale_from_session/2` are specified as returning `{:error, Exception.t()}`. Each reports an invalid locale as an exception struct rather than the `{module, message}` tuple its specification claimed — the same correction made to `Localize.HTML.Unit.select/3` in 1.0.0, which the others were missed in.

* `Localize.HTML.Month.select/3` and `month_options/1` now validate the `:locale` option, returning `{:error, Exception.t()}` as every other select does. They previously ignored an invalid locale and rendered month names in the default one, so a typo produced English months rather than an error.

## [1.0.1] — 2026-08-03

### Fixed

* `~q` now resolves the `#{locale}`, `#{language}` and `#{territory}` interpolation forms, which previously raised `a dynamic ~p interpolation must follow a static segment` at compile time in every position. Substituting the token left the enclosing `::binary` wrapper in place, so Phoenix saw a literal inside a dynamic segment and matched none of its route-verification clauses. Thanks to @sumerokr for the report. Closes #15.

* `mix phx.routes <Router>.LocalizedRoutes` now works, where it raised `function ... formatted_routes/1 is undefined`. The generated module hosts route definitions but is not a router, so the `formatted_routes/1` and `__helpers__/0` callbacks `Phoenix.Router.ConsoleFormatter` calls are now defined on it. Thanks to @sumerokr for the report. Closes #16.

### Documentation

* Align the documentation module names to the canonical Phoenix generator forms, and require `~> 1.0` in the installation snippets rather than the long-superseded `~> 0.1.0`. Thanks to @sumerokr for the PRs. Closes #13, #14.

* `Localize.VerifiedRoutes` documents that every option other than `:gettext` passes through to `Phoenix.VerifiedRoutes`, and that `:statics` in particular must be kept when converting from `use Phoenix.VerifiedRoutes` — without it the asset paths in the default Phoenix layouts warn that no route matches ([#16](https://github.com/elixir-localize/localize_web/issues/16)).

### Removed

* The `LocalizeWeb` module. It defined no functions — only a moduledoc listing the plugs, routes and HTML helpers, all of which live under `Localize.*` and are unaffected.

## [1.0.0] — 2026-07-31

The first stable release, built on Localize 1.0.

### Changes

* Requires `localize ~> 1.0`.

### Fixed

* `Localize.HTML.Unit.select/3` is specified as returning `{:error, Exception.t()}`. Localize 1.0 reports an invalid unit or locale as an exception struct rather than a `{module, message}` tuple, so the previous specification did not describe what the function returns.

* `currency_options/1`, `locale_options/1`, `territory_options/1` and `unit_options/1` no longer claim to return an error tuple. They validate by raising, so the documented error return could not occur.

## [0.8.0] — 2026-06-25

### Bug Fixes

* `Localize.Plug.PutSession` no longer rewrites the session (and emits a redundant `Set-Cookie`) when the stored locale is unchanged, avoiding needless response bandwidth and preventing caching layers from treating responses as private. Ported from `ex_cldr_plugs` with thanks @maltoe.

## [0.7.0] — 2026-05-13

### Enhancements

* `Localize.HTML.Message` — new function component (and `Localize.HTML.message/1` facade) that renders an MF2 message preserving inline markup. The `link` default renderer uses Phoenix's `<.link>` and so accepts `href`, `navigate`, or `patch` MF2 attributes; per-call `:components` and `config :localize_web, :mf2_markup, components: %{…}` override the defaults, and unknown tags raise `Localize.HTML.Message.UnknownMarkupError`.

* `Localize.HTML.t/1` and `t/2` — new compile-time macros for HEEx templates that combine Gettext extraction, MF2 binding interpolation, and markup rendering in one call: `{t("Read {#bold}terms{/bold}")}`. Elixir `#{@user.name}` interpolations have the `assigns` prefix stripped so derived binding names match what a developer would write (`@user.name` → `user_name`).

### Test infrastructure

* `mix test` now runs `mix localize.download_locales` first, populating CLDR data for the locales referenced by the suite (`en`, `fr`, `de`, `th`, `ja`, `ar`, `zh`, `zh-Hans`, `zh-Hant`). Fresh checkouts and CI no longer fail on missing locale display data.

## [0.6.0] — 2026-05-11

### Enhancements

* Add `path_for/2` and `url_for/2` macros to `Localize.VerifiedRoutes` to render a verified path or URL in an explicit locale without changing the process-wide locale, supporting language-switcher and hreflang use cases that need every configured locale rendered in one template pass.

## [0.5.1] — 2026-04-25

### Bug Fixes

* Ignore out-of-range and zero-weight q-values when parsing `accept-language` headers per RFC 9110. Thanks to @rubas for the PR. Closes #6.

* Expose `month_select/3` and `month_options/1` on the `Localize.HTML` facade as documented in the moduledoc. Thanks to @rubas for the PR. Closes #9.

* Honor the `:calendar` option in `Localize.HTML.Month` by sourcing month labels from the CLDR calendar returned by the calendar module's `cldr_calendar_type/0` function. Thanks to @rubas for the PR. Closes #10.

### Changes

* Document that `fetch_session/1` must run before `Localize.Plug.PutLocale` when `:session` or `:cookie` sources are used. Thanks to @rubas for the PR. Closes #7.

## [0.5.0] — 2026-04-17

### Bug Fixes

* Be more lenient when parsing invalid `accept-language` headers. Duplicate `q=` might be invalid syntax but they shouldn't crash the parser. Thanks to @woylie for the report. Closes #3.

## [0.4.0] — 2026-04-16

### Changes

* Don't call `Localize.default_locale/0` at compile time. That causes `localize` to be loaded at compile time which causes issues on machines with constrained resources. Defer the call to runtime.

## [0.3.0] — 2026-04-16

### Changes

* Make `phoenix_html_helpers` a required dependency (it was optional).

## [0.2.0] — 2026-04-15

### Changes

* Fix docs links in the package.

## [0.1.0] — 2026-04-13

### Highlights

Initial release of `localize_web`, providing Phoenix integration for the [Localize](https://hex.pm/packages/localize) library. This library consolidates the functionality previously provided by `ex_cldr_plugs`, `ex_cldr_routes`, and `cldr_html` into a single package.

* **Locale discovery plugs** that detect the user's locale from the accept-language header, query parameters, URL path, session, cookies, hostname TLD, or custom functions. Includes session persistence and LiveView support.

* **Compile-time route localization** that translates route path segments using Gettext, generating localized routes for each configured locale. Supports locale interpolation, nested resources, and all standard Phoenix route macros.

* **Verified localized routes** via the `~q` sigil, providing compile-time verification of localized paths that dispatch to the correct translation based on the current locale.

* **Localized HTML form helpers** that generate `<select>` tags and option lists for currencies, territories, locales, units of measure, and months with localized display names.

See the [README](README.md) for full documentation and usage examples.
