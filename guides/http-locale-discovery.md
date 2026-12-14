# HTTP locale discovery

This guide covers detecting the user's locale from HTTP requests, persisting it in the session, and restoring it in LiveView using the plugs provided by `localize_web`.

## Prerequisites

Add `localize_web` and a Gettext backend to your project:

```elixir
# mix.exs
def deps do
  [
    {:localize_web, "~> 1.7"},
    {:gettext, "~> 1.0"}
  ]
end
```

Define a Gettext backend if you don't already have one. Give it the [ICU MessageFormat 2](https://hexdocs.pm/localize/Localize.Gettext.Interpolation.html) interpolation, so its messages are formatted by Localize with CLDR plural rules, select expressions, and number and date formatting:

```elixir
# lib/my_app_web/gettext.ex
defmodule MyAppWeb.Gettext do
  use Gettext.Backend,
    otp_app: :my_app,
    interpolation: Localize.Gettext.Interpolation
end
```

## Standalone Accept-Language parsing

The simplest way to detect a user's preferred locale is from the `Accept-Language` HTTP header sent by the browser. If that is all you need, use `Localize.Plug.AcceptLanguage`:

```elixir
# lib/my_app_web/router.ex
pipeline :browser do
  plug :accepts, ["html"]
  plug :fetch_session
  plug Localize.Plug.AcceptLanguage
end
```

The detected locale is stored in `conn.private[:localize_locale]` and can be retrieved with:

```elixir
iex> locale = Localize.Plug.AcceptLanguage.get_locale(conn)
```

By default, a warning is logged when no configured locale matches the header. This can be changed or disabled:

```elixir
plug Localize.Plug.AcceptLanguage, no_match_log_level: :debug
plug Localize.Plug.AcceptLanguage, no_match_log_level: nil
```

## Full locale discovery with PutLocale

For most applications, use `Localize.Plug.PutLocale` which checks multiple sources in priority order and sets the locale from the first match:

```elixir
# lib/my_app_web/router.ex
pipeline :browser do
  plug :accepts, ["html"]
  plug :fetch_session
  plug Localize.Plug.PutLocale,
    from: [:route, :path, :query, :session, :accept_language],
    param: "locale",
    gettext: MyAppWeb.Gettext
  plug Localize.Plug.PutSession
end
```

The Localize process locale is always set via `Localize.put_locale/1`. When a `:gettext` backend (or list of backends) is provided, the locale is also set on each Gettext backend.

### How source priority works

The `:from` option controls the order of locale source lookup. The example shows the default order, which applies when `:from` is omitted:

1. The locale of a localized route (e.g. `/fr/utilisateurs`) is checked first.

2. Then path parameters (e.g. `/:locale/users`).

3. Then query parameters (e.g. `?locale=fr`).

4. Then the session, which preserves the user's previous choice on pages whose URL carries no locale.

5. Finally, the accept-language header, which gives first-time visitors a sensible default.

A locale in the URL is an explicit choice, so it wins over the session and the browser. Put `:session` or `:accept_language` earlier only if a stored preference should override the URL.

The first source that yields a valid locale wins. Remaining sources are not consulted.

A source yields a locale only when what it holds matches a locale the application supports. An identifier that is valid and matches none is passed over, and the next source is consulted: `?locale=pt` where Portuguese is not supported, or `?locale=tlh`, a language CLDR has no data for. `Localize.validate_locale/1` would answer both with the default locale, which is right for formatting and is not what the visitor asked for. The root locale is taken when it is asked for by name, as `und`. The locale of a host's territory is tested the same way, so `example.br` yields nothing where Portuguese is not supported.

### Locales known only at runtime

The supported locales are those configured for Localize by default. An application that serves a different set of locales per request, such as one site among many whose languages are kept in a database, gives the plug its own list with the `:supported` option. A function named by a `{Module, function}` tuple is called with the `conn` and the plug's options and returns the list for that request:

```elixir
plug Localize.Plug.PutLocale,
  from: [:path, :session, :accept_language],
  supported: {MyApp.Sites, :locales}
```

```elixir
defmodule MyApp.Sites do
  def locales(conn, _options) do
    site = MyApp.Sites.for_host(conn.host)
    site.locale_codes
  end
end
```

`Localize.Plug.LocalePrefix` calls its functions with a `Localize.Routes.Request` rather than the `conn`, since its LiveView hook has none. A site that uses both writes the lookup once against a request and gives `PutLocale` a function that builds one with `Localize.Routes.Request.from_conn/1`, as the [runtime locale routing](runtime-locale-routing.md) guide shows.

The URL, the session, the accept-language header and every other source but a localized route and a `{Module, function}` source are then matched against the list, and the locale found is the validated language tag of the entry that matched: `accept-language: de-CH, en;q=0.5` with `["en", "fr"]` sets the `en` tag, where matching against configured locales that include German would have set a `de-CH` tag. Each entry should be a locale Localize is configured for, since one that is not is formatted with another locale's data. `Localize.Plug.AcceptLanguage` takes the same option, and `Localize.AcceptLanguage.best_match/2` takes a list.

### A language prefix on the path

Many sites name the language in the first segment of the address, and leave it out for the primary language: `/about` in English and `/fr/about` in French. A `/:locale` scope alone cannot route the unprefixed addresses, and a CMS that answers every address with one catch-all route has no `:locale` parameter at all. The `:path_prefix` source reads the first segment of `conn.path_info` instead:

```elixir
plug Localize.Plug.PutLocale,
  from: [:path_prefix, :session, :accept_language],
  supported: {MyApp.Sites, :locales}
```

The segment is a hit only when, validated, it is the same language tag as a supported locale, so `/FR/about` and `/zh_hant/about` name `fr` and `zh-Hant`. Unlike an identifier in a query parameter, it is not matched by closeness: the prefix is part of the application's own addresses, so `/fr-ca/about` is not read as French where only `fr` is supported, and a page whose slug happens to resemble a language is never taken for one. The plug leaves the segment in the path, where the router matches it, and `Localize.Plug.PutLocale.get_locale_source/1` returns `:path_prefix` when it decided. Redirecting the default locale's prefix, routing both forms of an address from one router block, live navigation and building addresses in each language are covered in the [runtime locale routing guide](runtime-locale-routing.md).

### A locale from the host

The `:host` source infers a locale from the domain the request was made to. A domain names a territory, not a language, so the language is inferred, and the inference is CLDR's: the territory's likely language in its likely subtags data.

```elixir
plug Localize.Plug.PutLocale,
  from: [:route, :session, :accept_language, :host]
```

`Localize.Plug.PutLocale.locale_from_host/2` does the inference, in four steps:

1. The last label of `conn.host` is the top-level domain, in any case. No other label is read: `fr.example.ca` is `.ca`, and `example.co.uk` is `.uk`.

2. Only a two-letter ASCII country-code domain names a territory. A generic domain (`.com`, `.org`, `.app`), an internationalized country-code domain (`.рф`, written `xn--p1ai`), a single-label host such as `localhost`, an IP address and a host ending in a dot yield nothing. So do the country-code domains mostly bought for their letters rather than their country: `.ai`, `.cc`, `.co`, `.fm`, `.gg`, `.io`, `.ly`, `.me`, `.nu`, `.sh`, `.st`, `.to`, `.tv` and `.ws`. The `:generic_tlds` option replaces that list, so `generic_tlds: []` lets a Colombian site's `.co` name Colombia.

3. The domain is validated as a territory, with CLDR's territory aliases: `.uk` is `GB` and `.su` is `RU`. A two-letter domain that names no territory yields nothing.

4. The locale is the territory's likely language with the territory: `example.au` is `en-AU`, `example.ch` is `de-CH`, `example.be` is `nl-BE` and `example.br` is `pt-BR`. It is inferred whether or not the application supports that language.

The plug then matches that locale against the supported locales, as it does every other source. When it matches none, the host yields nothing and the next source is consulted. With Localize configured for `en`, `fr` and `de`:

| Host | Inferred | No `:supported` option | `supported: ["en", "fr", "de"]` | `supported: ["en-AU", "fr"]` |
|---|---|---|---|---|
| `example.au` | `en-AU` | `en-AU` | `en` | `en-AU` |
| `example.uk` | `en-GB` | `en-GB` | `en` | `en-AU` |
| `example.ch` | `de-CH` | `de-CH` | `de` | nothing |
| `example.be` | `nl-BE` | nothing | nothing | nothing |
| `example.br` | `pt-BR` | nothing | nothing | nothing |

Matched against the configured locales, the locale keeps the territory. Its data is that of the configured locale serving it, `en` for `en-AU` unless `en-AU` is configured, while anything Localize derives from the territory is Australian: a currency format shows `A$1,234.50`, where `en` shows `$1,234.50`, and the `lang` attribute `Localize.HTML.Document.attributes/1` writes is `en-AU`. Matched against a `:supported` list, the locale is the validated tag of the entry that matched, as for every source, so `example.au` sets `en`.

The likely subtags data gives one language for each territory, so a territory's other languages are never inferred. `.be` is Dutch: where Dutch is not supported, a Belgian domain yields nothing although French and German are official there. `.ch` is German, never French or Italian; `.ca` is English, never French; `.in` is Hindi, never English. That is why `:host` belongs after the sources that carry a language — the path, the session, `accept-language` — rather than before them. A site whose hosts name their language another way, such as `fr.example.ca`, finds it with a `{Module, function}` source.

A locale inferred from the host is not a visitor's choice. `Localize.Plug.PutSession` stores it by default, and does not when its `:from` option leaves `:host` out (see [Storing only a locale the visitor chose](#storing-only-a-locale-the-visitor-chose)).

### The :param option

The `:param` option specifies the parameter name to look for in query, path, body, and cookie sources. The default is `"locale"`. For example, with `param: "lang"`, the plug will look for `?lang=fr` in query params or a `lang` path parameter.

### Configuring Gettext

The `:gettext` option accepts a single Gettext backend module or a list of backends:

```elixir
# Single backend
plug Localize.Plug.PutLocale, gettext: MyAppWeb.Gettext

# Multiple backends
plug Localize.Plug.PutLocale, gettext: [MyAppWeb.Gettext, MyOtherApp.Gettext]

# Backends known only at runtime, such as one per site of a CMS
plug Localize.Plug.PutLocale, gettext: {MyApp.Sites, :gettext_backends}
```

A `{Module, function}` or `{Module, function, args}` tuple is called on each request with the `conn` and the plug's options, followed by `args`, and returns a backend or a list of them. A value it returns that is not a Gettext backend is logged and left out. When `Localize.Plug.LocalePrefix` later serves another locale, it sets that locale on the same backends.

When omitted, only the Localize process locale is set and no Gettext locale is configured.

The Gettext backend uses the [Localize.Gettext.Interpolation](https://hexdocs.pm/localize/Localize.Gettext.Interpolation.html) module, which supports ICU MessageFormat 2 (MF2). MF2 provides locale-aware plural rules, select expressions, and number/date formatting directly in your translation strings. See the [Localize.Message documentation](https://hexdocs.pm/localize/Localize.Message.html) for the full MF2 syntax reference.

A backend is given the one of its known locales that the request's locale matches, so `fr-CA` sets `"fr"`. A locale that matches none of them, such as `ja` for a backend with only English and French, leaves the backend's locale as it was and logs a warning. An application that reads the Gettext locale as the current language, and translates some of its languages at runtime, sets `gettext_locale: :always`: such a locale is then set as its canonical tag, `"ja"`, with no warning, and Gettext returns each message untranslated.

```elixir
plug Localize.Plug.PutLocale, gettext: MyAppWeb.Gettext, gettext_locale: :always
```

`Localize.Plug.put_locale_from_session/2` and the `Localize.Live.LocalePrefix` hook take the same `:gettext_locale` option, and a `:gettext` backend or list of them.

### The default locale

When no source provides a locale, the `:default` option determines the fallback:

```elixir
# Use a specific locale (default is Localize.default_locale/0)
plug Localize.Plug.PutLocale, default: "en"

# Disable the fallback entirely
plug Localize.Plug.PutLocale, default: :none

# Use a custom function
plug Localize.Plug.PutLocale, default: {MyAppWeb.Locale, :resolve_default}
```

### The `vary` response header

The plug adds a `vary` response header naming each request header it read to find the locale: `accept-language` for `:accept_language`, and `cookie` for `:session` and `:cookie`. A source read before the one that decided counts too, because a value there would have changed the locale. With the default `:from` and no locale in the URL, a response carries `vary: cookie` when the session holds a locale and `vary: cookie, accept-language` when it does not; a locale found in the route, the path or the query adds none.

The header tells a shared cache which requests a stored response may be reused for. Plug's default `cache-control` is `max-age=0, private, must-revalidate`, which keeps a response out of shared caches, and there the header changes nothing.

A shared cache that honours `vary: cookie` can reuse a response only for the visitor it was made for, so it works like a private cache. To cache localized pages in a shared cache, leave `:session` and `:cookie` out of `:from` on those routes, so the plug declares `accept-language` alone:

```elixir
plug Localize.Plug.PutLocale, from: [:route, :path, :query, :accept_language]
```

Where the sources depend on the request, such as sites whose URL modes differ, `:from` is a function of the request that returns the list. It is called with the `conn` and the plug's options, and a `{Module, function, args}` tuple adds `args` after them:

```elixir
plug Localize.Plug.PutLocale, from: {MyApp.Sites, :locale_sources}

def locale_sources(conn, _options) do
  case MyApp.Sites.url_mode(conn.host) do
    :prefix_others -> [:path_prefix]
    :prefix_all -> [:path_prefix, :session, :accept_language]
  end
end
```

Not every cache honours `vary`. Some store no response that has a `vary` other than `accept-encoding`, as [Akamai's edge servers](https://techdocs.akamai.com/property-mgr/docs/rm-vary-header) do by default, so `vary: accept-language` keeps a page out of such a cache as well. Others ignore `vary` until they are configured to honour it, as [Cloudflare](https://blog.cloudflare.com/vary-support/) does. A locale in the URL adds no `vary` and gives each language its own cache key, so it is the form every cache handles.

An application that declares how its responses vary itself turns the plug's header off with `vary: false`. The default is `true`.

```elixir
plug Localize.Plug.PutLocale, vary: false
```

One such application keeps the locale in the session and has a cache of its own in the plug pipeline. A plug that runs before the cache copies the session's locale into a request header, the cache keys on that header, and the application sends a `vary` that names it. The plug's `vary: cookie` would then only split the cache by visitor, so it is turned off. This works for a cache inside the application alone: a cache in front of the application sees the request before that header is written.

With `vary: false` the plug adds no `vary` header at all. If `:session` or `:cookie` is still in `:from` and nothing else declares it, a cache in front of the application serves one visitor's language to another.

A response that writes the session is made for one visitor, and should say so. `Localize.Plug.PutSession` writes the session when the locale it stores differs from the one already there, and a cache that stores that response answers the next visitor in the application's place: their choice of locale never reaches the application, and is lost. Send such a response with `cache-control: private`, which is Plug's default, and keep `public` for the responses that set no cookie. `Localize.Plug.PutSession.stored?/1` says whether the plug wrote the session for a request:

```elixir
def put_cache_control(conn, _options) do
  if Localize.Plug.PutSession.stored?(conn) do
    put_resp_header(conn, "cache-control", "private")
  else
    put_resp_header(conn, "cache-control", "public, max-age=60")
  end
end
```

Do not decide it from where the locale came from. A locale in the path is on every request for that page, so a page made private for that reason would never be stored.

Storing only a locale the visitor chose, with the `:from` option of `Localize.Plug.PutSession`, means a visitor who never chooses sets no cookie, and two such visitors can be served from one stored response. For those visitors the `accept-language` header goes on deciding, so a cache that matches it as written stores one response for each way a browser writes it. A cache that normalises the header before the lookup stores one for each language.

### The `content-language` response header

With `content_language: true` the plug names the language of the response in a `content-language` header, the canonical BCP 47 tag of the locale it set:

```elixir
plug Localize.Plug.PutLocale,
  from: [:path_prefix, :session, :accept_language],
  content_language: true
```

A request for `/fr/about` is answered with `content-language: fr`. The header is off by default. It describes the response rather than choosing it, so it adds nothing to `vary`, and most search engines rely on the page's `lang` and `hreflang` annotations instead; it is for clients and caches that read it. A later plug can replace it.

### Avoiding Localize calls at compile time

Plug options in a Phoenix router pipeline are evaluated when the module compiles. This means any `Localize.*` function call in a plug option executes during `mix compile`, which forces the Localize application to boot inside the compiler's VM and load CLDR data into memory. On memory-constrained build environments (CI runners, Docker builders, Fly.io remote builders) this can cause the compilation to be killed with an out-of-memory error.

The most common pitfall is using `Localize.default_locale/0` as the `:default` option:

```elixir
# ❌ Calls Localize.default_locale() at COMPILE TIME — loads CLDR data into the compiler VM.
plug Localize.Plug.PutLocale,
  default: Localize.default_locale(),
  gettext: MyAppWeb.Gettext
```

Instead, use a static atom or string for the default. The runtime behaviour is identical — `:en` is the default locale unless configured otherwise:

```elixir
# ✅ Static value — no Localize code runs at compile time.
plug Localize.Plug.PutLocale,
  default: :en,
  gettext: MyAppWeb.Gettext
```

If you need a default read from the application's configuration, use a `{Module, function}` tuple, so it is evaluated at runtime, on each request. The function is called with the `conn` and the plug's options, and returns `{:ok, locale}` with a validated `t:Localize.LanguageTag.t/0`; anything else sets no default:

```elixir
# ✅ A function of the request — evaluated at runtime, not compile time.
plug Localize.Plug.PutLocale,
  default: {MyAppWeb.Locale, :resolve_default},
  gettext: MyAppWeb.Gettext
```

```elixir
defmodule MyAppWeb.Locale do
  def resolve_default(_conn, _options) do
    :my_app
    |> Application.get_env(:default_locale, :en)
    |> Localize.validate_locale()
  end
end
```

The same principle applies anywhere a `Localize.*` function appears in module attributes, `@` attributes, or macro arguments that are evaluated at compile time — use static values or `{Module, function}` tuples instead.

## All locale sources

Beyond the common sources shown above, `Localize.Plug.PutLocale` supports these additional sources in the `:from` list:

* `:body` — looks for the locale parameter in `conn.body_params`.

* `:cookie` — looks for the locale parameter in the request cookies.

* `:path_prefix` — takes the first segment of the path when it names a supported locale exactly. See [A language prefix on the path](#a-language-prefix-on-the-path).

* `:host` — infers a locale from a country-code top-level domain: the territory's likely language with the territory, so `example.au` is `en-AU` and `example.co.uk` is `en-GB`. Generic domains such as `.com` yield nothing. See [A locale from the host](#a-locale-from-the-host).

* `:route` — reads the locale assigned to a route by the `localize/1` macro. See the [Phoenix Localized Routing](phoenix-localized-routing.md) guide for details.

* `{Module, function}` — calls `Module.function(conn, options)` and expects `{:ok, locale}` on success.

* `{Module, function, args}` — calls `Module.function(conn, options, ...args)` and expects `{:ok, locale}` on success.

### Custom locale resolution example

```elixir
defmodule MyAppWeb.LocaleResolver do
  def from_user(conn, _options) do
    case conn.assigns[:current_user] do
      %{preferred_locale: locale} when is_binary(locale) ->
        Localize.validate_locale(locale)
      _ ->
        {:error, :no_user}
    end
  end
end

# In the router
plug Localize.Plug.PutLocale,
  from: [{MyAppWeb.LocaleResolver, :from_user}, :session, :accept_language],
  gettext: MyAppWeb.Gettext
```

## Persisting locale in the session

`Localize.Plug.PutSession` saves the discovered locale to the session so it persists across requests. It should always be placed after `Localize.Plug.PutLocale` in the plug pipeline:

```elixir
plug Localize.Plug.PutLocale, ...
plug Localize.Plug.PutSession, as: :string
```

The `:as` option controls the storage format:

* `:string` (default) — converts the locale to a string before storing. This minimizes session size at the expense of CPU time to serialize and parse on subsequent requests.

* `:language_tag` — stores the full `%Localize.LanguageTag{}` struct. This minimizes CPU time at the expense of larger session storage.

The locale is stored under the session key `"localize_locale"` unless `Localize.Plug.PutLocale` is given another; see [Two locales in one session](#two-locales-in-one-session).

### Storing only a locale the visitor chose

By default the plug stores every locale it is given, including one that was only inferred from the `accept-language` header. A first visit therefore writes the session, and its response sets a cookie. That costs more than it looks: Varnish and nginx, among others, will not store a response that sets a cookie, and from the next request on the session decides the locale, so the response varies on the cookie.

The `:from` option names the sources whose locale is stored. It takes the same names as the `:from` option of `Localize.Plug.PutLocale`, and `:default` for the locale the `:default` option supplies:

```elixir
plug Localize.Plug.PutLocale
plug Localize.Plug.PutSession, from: [:route, :path, :query, :body]
```

A locale the visitor chose, in the URL or a form, is stored. One inferred from `accept-language`, the host or the default is not, and it is inferred again on the next request. A visitor who never chooses is given no cookie by these plugs.

Leave `:route` and `:path` out as well if a visit to a localized URL should not replace a choice already stored. `Localize.Plug.PutLocale.get_locale_source/1` returns the source that decided, for a plug of your own.

The default is `:all`, which stores a locale from any source, and a connected LiveView relies on it unless the live session is given the locale another way: see [LiveView Integration](#liveview-integration).

### Two locales in one session

An application may keep two locales for one visitor, such as the language they read the site's pages in and the language of its admin. Each pipeline gives `Localize.Plug.PutLocale` its own `:session_key`. The `:session` source reads that key, `Localize.Plug.PutSession` writes under it and `Localize.Plug.live_session_locale/1` hands the locale to a LiveView under it, so the key is named once per pipeline:

```elixir
pipeline :admin do
  plug :fetch_session
  plug Localize.Plug.PutLocale, from: [:query, :session], session_key: "admin_locale"
  plug Localize.Plug.PutSession
end
```

An `on_mount` callback reads the same key with `Localize.Plug.put_locale_from_session(session, session_key: "admin_locale")`, and `Localize.Routes.localize_live_session/3` takes a `:session_key` for localized live routes. `Localize.Plug.PutLocale.get_session_key/1` returns the key a request used.

## LiveView integration

In LiveView, the HTTP plug pipeline runs only on the initial page load. For subsequent live navigation, the locale must be restored from the session in the `on_mount` callback:

```elixir
defmodule MyAppWeb.LocaleLive do
  def on_mount(:default, _params, session, socket) do
    _ = Localize.Plug.put_locale_from_session(session, gettext: MyAppWeb.Gettext)
    {:cont, socket}
  end
end
```

Then attach it in your router:

```elixir
live_session :default, on_mount: [MyAppWeb.LocaleLive] do
  scope "/", MyAppWeb do
    live "/dashboard", DashboardLive
  end
end
```

The `put_locale_from_session/2` function reads the locale from the session (stored by `Localize.Plug.PutSession`) and sets it for both Localize and Gettext in the LiveView process. Its result is not matched on: a first visit has no locale in the session, which returns `{:error, %Localize.Plug.NoSessionLocaleError{}}`, and the process keeps the default locale.

### Localized live routes

A live navigation mounts the next LiveView over the existing socket: no plug runs, the root layout (`<html lang>`, hreflang links) is not rendered again, and `on_mount` receives the session of the page the navigation started from. Inside a plain `live_session/3`, a live navigation from `/en/video` to `/fr/vidéo` therefore renders the French route in English.

Define localized live routes with `localize_live_session/3` instead. It defines one live session per locale (`:default_en`, `:default_fr`, and so on) and adds that locale to each live session's session. LiveView performs a full page load when a navigation crosses into another live session, so switching locale reloads the page and runs the plug pipeline, while navigation within one locale stays live:

```elixir
localize_live_session :default, on_mount: [MyAppWeb.LocaleLive] do
  scope "/", MyAppWeb do
    localize do
      live "/#{locale}/video", VideoLive
      live "/#{locale}/audio", AudioLive
    end
  end
end

live_session :unlocalized, on_mount: [MyAppWeb.LocaleLive] do
  scope "/", MyAppWeb do
    live "/dashboard", DashboardLive
  end
end
```

Every route inside `localize_live_session/3` must be inside a `localize` block; keep unlocalized live routes in their own `live_session/3`. A localized `live` route defined for more than one locale outside `localize_live_session/3` produces a compile-time warning.

### When only a chosen locale is stored

A connected LiveView cannot read the `accept-language` header, so the session is the only place it can take the locale from. When `Localize.Plug.PutSession` stores only a locale the visitor chose, a visitor who has not chosen has none in the session cookie: the page renders in the locale of their browser and the LiveView then mounts in the default locale.

Give the live session `Localize.Plug.live_session_locale/1` as its `:session`. LiveView calls it with the `conn` of the request and signs the result into the page, so the locale the plug resolved reaches `on_mount` without being written to the cookie:

```elixir
live_session :unlocalized,
  on_mount: [MyAppWeb.LocaleLive],
  session: {Localize.Plug, :live_session_locale, []} do
  scope "/", MyAppWeb do
    live "/dashboard", DashboardLive
  end
end
```

`localize_live_session/3` already passes the locale of a localized route this way, so only live sessions that are not localized need it.

### The document's language and direction

Every page carries its locale on `<html>`: `lang`, which a screen reader chooses its voice from, and `dir`, which is `rtl` for Arabic, Persian, Hebrew or Urdu. `Localize.HTML.Document.html/1` renders the element of a root layout with both, taking the direction from CLDR's script data, so no list of right-to-left languages needs to be kept:

```heex
<Localize.HTML.Document.html locale={@locale} class="h-full">
  <head>...</head>
  <body>{@inner_content}</body>
</Localize.HTML.Document.html>
```

A root layout is rendered once per HTTP request. A live session whose pages change locale, such as one catch-all route that serves every language, keeps the first page's `lang` and `dir` through a live navigation to a page in another language. `Localize.HTML.Document.live_locale/1`, placed in the live view's layout, sets both on `<html>` whenever such a page mounts:

```heex
<Localize.HTML.Document.live_locale locale={@locale} />
```

Localized routes made by `Localize.Routes.localize_live_session/3` need neither the element nor a hook, since a navigation to another locale there is a full page load. `Localize.HTML.Document.attributes/1` returns `{:ok, [lang: "fa", dir: "rtl"]}` for a template of your own.

## Accessing the locale in controllers and views

After the plug pipeline runs, the locale is available in several ways:

```elixir
# From the conn (set by PutLocale)
locale = Localize.Plug.PutLocale.get_locale(conn)

# From the Localize process dictionary
locale = Localize.get_locale()
```

## Putting it all together

A typical Phoenix application plug pipeline for full localization support:

```elixir
pipeline :browser do
  plug :accepts, ["html"]
  plug :fetch_session
  plug :fetch_live_flash
  plug :put_root_layout, html: {MyAppWeb.Layouts, :root}
  plug :protect_from_forgery
  plug :put_secure_browser_headers
  plug Localize.Plug.PutLocale,
    from: [:route, :session, :accept_language],
    gettext: MyAppWeb.Gettext
  plug Localize.Plug.PutSession
end
```

Note that `:route` is listed first in `:from`. This means that when a user visits a localized route (e.g. `/fr/utilisateurs`), the locale embedded in that route takes priority. The session serves as a fallback for non-localized routes, and the accept-language header provides a sensible default for first-time visitors.
