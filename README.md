# Localize Web

![Build status](https://github.com/elixir-localize/localize_web/actions/workflows/ci.yml/badge.svg)
[![Hex.pm](https://img.shields.io/hexpm/v/localize_web.svg)](https://hex.pm/packages/localize_web)
[![Hex.pm](https://img.shields.io/hexpm/dw/localize_web.svg?)](https://hex.pm/packages/localize_web)
[![Hex.pm](https://img.shields.io/hexpm/dt/localize_web.svg?)](https://hex.pm/packages/localize_web)
[![Hex.pm](https://img.shields.io/hexpm/l/localize_web.svg)](https://hex.pm/packages/localize_web)

Phoenix integration for the [Localize](https://hex.pm/packages/localize) library providing plugs for locale discovery, compile-time route localization, and HTML form helpers for localized data.

## Features

* **[Locale Discovery](https://hexdocs.pm/localize_web/http-locale-discovery.html)** — detect the user's locale from the accept-language header, query parameters, URL path, session, cookies, hostname TLD, or custom functions.

* **[Session Persistence](https://hexdocs.pm/localize_web/http-locale-discovery.html#persisting-locale-in-the-session)** — store the discovered locale in the session for subsequent requests and LiveView connections.

* **[Compile-time Route Localization](https://hexdocs.pm/localize_web/phoenix-localized-routing.html)** — translate route path segments using Gettext at compile time and generate localized routes for each configured locale.

* **[Verified Localized Routes](https://hexdocs.pm/localize_web/phoenix-localized-routing.html#verified-localized-routes-with-q)** — the `~q` sigil provides compile-time verified localized routes that dispatch to the correct translated path based on the current locale.

* **[Runtime Locale Prefixes](https://hexdocs.pm/localize_web/runtime-locale-routing.html)** — serve `/about` and `/fr/about` with the locale decided at runtime: two URL modes with their redirects, one router block for both forms of an address, the same rules on live navigation, and addresses for links and language switchers.

* **[Document Language and Direction](https://hexdocs.pm/localize_web/http-locale-discovery.html#the-document-s-language-and-direction)** — render `<html lang dir>` for the page's locale, right to left for Arabic or Persian from CLDR script data, and keep it current across live navigation.

* **[Language Switcher](https://hexdocs.pm/localize_web/localized-html-helpers.html#language-switcher)** — links to the page in each of its languages, each named in itself and cased for a menu, with `lang`, `dir` and `aria-current`, from the same map of locale to URL as the hreflang annotations.

* **[hreflang Annotations](https://hexdocs.pm/localize_web/phoenix-localized-routing.html#generating-hreflang-links)** — render validated `rel="alternate"` `hreflang` link sets from the generated route helpers, from verified routes, or from any map of locale to URL.

* **[HTML Form Helpers](https://hexdocs.pm/localize_web/localized-html-helpers.html)** — generate `<select>` tags and option lists for currencies, territories, territory subdivisions, locales, units of measure, and months with localized display names.

## Supported Elixir and OTP versions

Localize Web requires **Elixir 1.17+** and **Erlang/OTP 26+**.

## Installation

Add `localize_web` to your list of dependencies in `mix.exs`:

```elixir
def deps do
  [
    {:localize_web, "~> 1.7"}
  ]
end
```

## Quick start

### Locale discovery

Add the locale plugs to your Phoenix browser pipeline after `fetch_session`:

```elixir
pipeline :browser do
  plug :accepts, ["html"]
  plug :fetch_session

  plug Localize.Plug.PutLocale, gettext: MyApp.Gettext

  plug Localize.Plug.PutSession
end
```

`Localize.Plug.PutLocale` reads the `:session` source with `Plug.Conn.get_session/2`, so `fetch_session` must run first. If `:cookie` is used outside a browser/session pipeline, fetch cookies before `PutLocale`; `fetch_session` already does that in the browser pipeline.

### LiveView support

Restore the locale in your LiveView `on_mount` callback:

```elixir
def on_mount(:default, _params, session, socket) do
  _ = Localize.Plug.put_locale_from_session(session, gettext: MyApp.Gettext)
  {:cont, socket}
end
```

The result is not matched on: a first visit has no locale in the session, and the process keeps the default locale.

Define localized live routes with `localize_live_session/3` rather than `live_session/3`. It puts each locale's routes into their own live session, so a live navigation to another locale reloads the page in that locale:

```elixir
localize_live_session :default, on_mount: [MyAppWeb.LocaleLive] do
  localize do
    live "/#{locale}/dashboard", DashboardLive
  end
end
```

### Localized routes

Configure your router with localized routes:

```elixir
defmodule MyApp.Router do
  use Phoenix.Router
  use Localize.Routes, gettext: MyApp.Gettext

  localize do
    get "/pages/:page", PageController, :show
    resources "/users", UserController
  end
end
```

Provide translations in `priv/gettext/{locale}/LC_MESSAGES/routes.po` for each path segment.

### Verified localized routes

Use the `~q` sigil for compile-time verified localized paths:

```elixir
use Localize.VerifiedRoutes,
  router: MyApp.Router,
  endpoint: MyApp.Endpoint,
  gettext: MyApp.Gettext

# In templates:
~q"/users"
```

### HTML helpers

Generate localized select tags and option lists, named in the current locale and sorted in its collation:

```elixir
iex> Localize.put_locale(:en)
iex> Localize.HTML.Territory.select(:my_form, :territory, territories: [:AU, :NZ], selected: :AU)
...> |> Phoenix.HTML.safe_to_string()
"<select id=\"my_form_territory\" name=\"my_form[territory]\"><option selected value=\"AU\">🇦🇺 Australia</option><option value=\"NZ\">🇳🇿 New Zealand</option></select>"
iex> Localize.HTML.Currency.currency_options(currencies: [:USD, :EUR, :JPY])
[{"EUR - Euro", "EUR"}, {"JPY - Japanese Yen", "JPY"}, {"USD - US Dollar", "USD"}]
iex> Localize.HTML.Locale.locale_options(locales: ["en", "fr", "de"])
[{"English", "en"}, {"French", "fr"}, {"German", "de"}]
```

## Documentation

* **[HTTP locale discovery](https://hexdocs.pm/localize_web/http-locale-discovery.html)** — finding the visitor's locale, keeping it in the session, and restoring it in LiveView.

* **[Phoenix localized routing](https://hexdocs.pm/localize_web/phoenix-localized-routing.html)** — routes translated at compile time with `localize/1`, and verified localized routes with `~q`.

* **[Runtime locale routing](https://hexdocs.pm/localize_web/runtime-locale-routing.html)** — `/about` beside `/fr/about`, with the locale decided at runtime.

* **[Localized HTML helpers](https://hexdocs.pm/localize_web/localized-html-helpers.html)** — select tags and option lists for currencies, territories, subdivisions, locales, units and months, and the language switcher.

* **[MF2 messages in HEEx](https://hexdocs.pm/localize_web/mf2-messages-in-heex.html)** — the `~t` sigil, the `t/1` macro and the `<.message>` component.

* **[Usage rules](https://hexdocs.pm/localize_web/usage-rules.html)** — conventions for coding agents that use `localize_web`.

Full documentation is available on [HexDocs](https://hexdocs.pm/localize_web).

## Acknowledgements

> #### Attribution {: .info}
>
> The localized routing in this library is based on `ex_cldr_routes` which was inspired by the work originally done by [Bart Otten](https://github.com/BartOtten) on `PhxAltRoutes` — which has evolved to the much enhanced [Routex](https://hex.pm/packages/routex). Users seeking a more comprehensive and extensible localized routing solution should consider [Routex](https://hex.pm/packages/routex) as an alternative to `Localize.Routes`.

## License

Localize Web is released under the Apache License 2.0; see [LICENSE.md](https://github.com/elixir-localize/localize_web/blob/v1.7.0/LICENSE.md).
