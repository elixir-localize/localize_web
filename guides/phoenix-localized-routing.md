# Phoenix localized routing

This guide covers compile-time route localization using the `localize/1` macro and verified localized routes using the `~q` sigil.

## Prerequisites

Localized routing requires a Gettext backend. Path segments are translated at compile time using `Gettext.dgettext/3` with the `"routes"` domain. Only locales defined in the Gettext backend can have localized routes.

```elixir
# mix.exs
def deps do
  [
    {:localize_web, "~> 1.7"},
    {:gettext, "~> 1.0"}
  ]
end
```

```elixir
# lib/my_app_web/gettext.ex
defmodule MyAppWeb.Gettext do
  use Gettext.Backend,
    otp_app: :my_app,
    interpolation: Localize.Gettext.Interpolation
end
```

## Router configuration

Add `use Localize.Routes` to your router alongside `use Phoenix.Router`:

```elixir
defmodule MyAppWeb.Router do
  use Phoenix.Router
  use Localize.Routes, gettext: MyAppWeb.Gettext

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug Localize.Plug.PutLocale,
      from: [:route, :session, :accept_language],
      gettext: MyAppWeb.Gettext
    plug Localize.Plug.PutSession
  end

  scope "/", MyAppWeb do
    pipe_through :browser

    localize do
      get "/pages/:page", PageController, :show
      resources "/users", UserController
    end
  end
end
```

The `localize/1` macro wraps standard Phoenix route macros (`get`, `post`, `put`, `patch`, `delete`, `resources`, `live`, etc.) and generates a localized version of each route for every locale in the Gettext backend.

Include `:route` in the `Localize.Plug.PutLocale` `:from` list so that the locale embedded in a matched route is automatically set for the request.

## Setting up route translations

Route translations use the Gettext domain `"routes"`. Create a PO file for each locale under `priv/gettext/{locale}/LC_MESSAGES/routes.po`:

```text
# priv/gettext/fr/LC_MESSAGES/routes.po
msgid ""
msgstr ""
"Language: fr\n"

msgid "pages"
msgstr "pages_fr"

msgid "users"
msgstr "utilisateurs"
```

```text
# priv/gettext/de/LC_MESSAGES/routes.po
msgid ""
msgstr ""
"Language: de\n"

msgid "pages"
msgstr "seiten"

msgid "users"
msgstr "benutzer"
```

Each `msgid` is a single path segment (the text between `/` characters in the route path). After compilation, the router contains routes for each locale:

* `/pages/:page` (English, the default).

* `/pages_fr/:page` (French).

* `/seiten/:page` (German).

If a translation is empty or missing for a given segment, the original English segment is used for that locale.

### One Gettext locale for each locale

Each Gettext locale is validated with `Localize.validate_locale/1`, and its routes belong to the locale it resolves to. Two Gettext locales can resolve to the same locale: with `it-CH` supported and `it` not, both `it` and `it_CH` resolve to `it-CH`. They then share the one set of `it-CH` routes, translated with `it_CH`, the Gettext locale `Localize.Locale.gettext_locale_id/2` picks for `it-CH`. A visitor whose locale is `it` or `it-IT` renders the page with the `it` catalogue, but links with `it_CH`, so the `it` route translations are never used.

`use Localize.Routes` warns at compile time when a backend's Gettext locales collapse like this. Support a locale for each of them, or remove all but one from the backend.

## Interpolating locale data into paths

Route paths can include locale interpolations using the `#{}` syntax. This is useful for URL schemes that embed the locale as a path prefix:

```elixir
localize do
  get "/#{locale}/pages/:page", PageController, :show
  get "/#{language}/help", HelpController, :index
  get "/#{territory}/store", StoreController, :index
end
```

The supported interpolations are:

* `locale` — the CLDR locale name (e.g., `en`, `fr`, `de`).

* `language` — the language code (e.g., `en`, `fr`, `de`).

* `territory` — the territory code (e.g., `us`, `fr`, `de`).

Interpolation is resolved at compile time. The first example above generates routes like `/en/pages/:page`, `/fr/pages_fr/:page`, and `/de/seiten/:page`.

## Localizing a subset of locales

By default, `localize/1` generates routes for all locales known to the Gettext backend. To restrict to specific locales, pass a list:

```elixir
localize [:en, :fr] do
  resources "/comments", CommentController
end
```

A single locale also works:

```elixir
localize "fr" do
  get "/chapters/:page", PageController, :show, as: "chap"
end
```

A route declared for some locales has no address in the others. The router's helpers know which locales each route was declared for, and give any other locale the default locale's route, or the first listed locale's when the default is not listed. `~q` renders a route for every Gettext locale, so link to these routes with `path_for/3`, `url_for/3` or `hreflang_links/2` and the router's list as `:locales`:

```elixir
path_for(Localize.get_locale(), "/comments", locales: [:en, :fr])
```

## Supported route macros

The `localize` macro supports all standard Phoenix route macros:

* `get`, `post`, `put`, `patch`, `delete`, `options`, `head` and `connect`.

* `resources`, including nested resources.

* `live`.

Localized `live` routes belong inside `localize_live_session/3` so that a live navigation to another locale reloads the page in that locale. See "Localized live routes" in the [HTTP locale discovery guide](http-locale-discovery.md).

## Nested resources

Nested resources are fully supported. Each level is localized independently:

```elixir
localize do
  resources "/users", UserController do
    resources "/faces", FaceController, except: [:delete] do
      resources "/#{locale}/visages", VisageController
    end
  end
end
```

## Localized route helpers

A `LocalizedHelpers` module is generated at compile time. If your router is `MyAppWeb.Router`, the helpers are at `MyAppWeb.Router.LocalizedHelpers`.

The helper functions automatically dispatch to the correct locale-specific route based on the current locale:

```elixir
iex> import MyAppWeb.Router.LocalizedHelpers
iex> Localize.put_locale("fr")
iex> page_path(conn, :show, "intro")
"/pages_fr/intro"

iex> Localize.put_locale("de")
iex> page_path(conn, :show, "intro")
"/seiten/intro"
```

The same helper name works for all locales. The current process locale determines which translated path is returned.

To disable helper generation:

```elixir
use Localize.Routes, gettext: MyAppWeb.Gettext, helpers: false
```

### Static and URL helpers

The `LocalizedHelpers` module also delegates to the standard Phoenix helpers:

* `path/2` — generates the path including any necessary prefix.

* `url/1` — generates the base URL without path information.

* `static_path/2`, `static_url/2`, `static_integrity/2` — static asset helpers.

## Generating hreflang links

The generated helpers include `*_links` functions that produce a map of locale id to URL, keyed by the `matched_locale_id` atom of each locale the route is declared for. These are used to build `<link rel="alternate" hreflang="...">` tags for SEO:

```elixir
iex> url_map = MyAppWeb.Router.LocalizedHelpers.page_links(conn, :show, "intro")
%{de: "http://localhost/seiten/intro", en: "http://localhost/pages/intro", fr: "http://localhost/pages_fr/intro"}

iex> {:ok, html} = MyAppWeb.Router.LocalizedHelpers.hreflang_links(url_map)
iex> Phoenix.HTML.safe_to_string(html)
"<link href=\"http://localhost/seiten/intro\" hreflang=\"de\" rel=\"alternate\">\n<link href=\"http://localhost/pages/intro\" hreflang=\"en\" rel=\"alternate\">\n<link href=\"http://localhost/pages_fr/intro\" hreflang=\"fr\" rel=\"alternate\">"
```

Place the HTML from `hreflang_links/1` in your layout's `<head>` section to help search engines discover the localized versions of your pages. It returns `{:error, exception}` rather than markup for a locale that does not resolve or a URL that is not fully qualified, both of which search engines ignore without saying so, so match on `{:ok, html}` where you render it.

## Verified localized routes with ~q

For compile-time verified routes, use `Localize.VerifiedRoutes` instead of `Phoenix.VerifiedRoutes`:

```elixir
# lib/my_app_web.ex
defp html_helpers do
  quote do
    use Localize.VerifiedRoutes,
      router: MyAppWeb.Router,
      endpoint: MyAppWeb.Endpoint,
      gettext: MyAppWeb.Gettext
  end
end
```

Then use the `~q` sigil in templates and controllers:

```heex
<.link navigate={~q"/users"}>Users</.link>
```

The `~q` sigil generates a `case` expression at compile time that dispatches to the correct localized `~p` path based on the current locale:

```elixir
# ~q"/users" compiles to something like:
case Localize.get_locale().matched_locale_id do
  :de -> ~p"/benutzer"
  :en -> ~p"/users"
  :fr -> ~p"/utilisateurs"
end
```

The `~p` sigil remains available for non-localized routes.

### Using ~q with url/1

The `url/1`, `url/2`, and `url/3` functions work with `~q` to produce full URLs:

```elixir
iex> Localize.put_locale("fr")
iex> url(~q"/users")
"http://localhost/utilisateurs"
```

### Locale interpolation in ~q

The `~q` sigil supports the same locale interpolations as the `localize` macro:

```elixir
~q"/#{locale}/pages/intro"
# Produces "/fr/pages_fr/intro" when the locale is :fr
```

`#{language}` and `#{territory}` are recognised in the same way, and the token may appear in any segment, not only the first:

```elixir
~q"/users/#{id}/faces/#{face_id}/#{locale}/visages"
```

Despite the syntax, `locale` is not a variable — it is a token the sigil recognises, resolved at compile time once per locale branch, and no binding of that name is consulted. A path may mix it freely with genuine runtime interpolation such as `#{id}` above.

`~q` also accepts a colon form — `~q"/:locale/pages/intro"` — which does the same thing. Prefer the interpolation form: it is the only one the `localize` macro accepts when *defining* routes, because in a router `:locale` is an ordinary Phoenix path parameter and is left untouched. Using the interpolation form in both places keeps route definitions and the paths that reference them written the same way.

### Rendering a path or URL in a specific locale

`~q` dispatches on the *current* process locale (`Localize.get_locale/0`). When you need to render a link in a different locale at the call site — without changing the process locale — use `path_for/3` and `url_for/3`. Typical use cases are language switchers and emitting hreflang links per locale in one template pass.

```heex
<.link navigate={path_for(:fr, "/users")}>Français</.link>
<.link navigate={path_for(:de, "/users")}>Deutsch</.link>
```

The locale argument can also be a runtime expression, which is the more common form when the locale list is iterated:

```heex
<.link :for={locale <- [:en, :fr, :de]} navigate={path_for(locale, "/users")}>{locale}</.link>
```

`url_for/3` returns a full URL via `Phoenix.VerifiedRoutes.url/1`:

```elixir
url_for(:fr, "/users")
#=> "http://localhost/utilisateurs"
```

The route argument accepts the same form as `~q` — a string literal with optional `#{...}` interpolations and `:locale` / `:language` / `:territory` substitutions.

For ad-hoc blocks where you need a whole region of code to run under a specific locale (perhaps because you also want locale-sensitive number or date formatting), `Localize.with_locale/2` temporarily switches the locale and restores it afterwards:

```elixir
Localize.with_locale(:fr, fn -> ~q"/users" end)
#=> "/utilisateurs"
```

Use `path_for/3` for single-call locale forcing; use `Localize.with_locale/2` for whole-block temporary locale changes.

For hreflang annotations there is no need to iterate the locales yourself. `hreflang_links/2` renders a route once per locale configured in the Gettext backend and returns the `<link rel="alternate" hreflang="...">` set for the page `<head>`, validating each locale and URL as `Localize.HTML.Hreflang.links/2` does:

```heex
<%= case hreflang_links("/users") do %>
  <% {:ok, links} -> %><%= links %>
  <% {:error, _} -> %>
<% end %>
```

## Inspecting localized routes

Localized routes are stored in a `LocalizedRoutes` submodule. You can inspect them with the `phx.routes` mix task:

```bash
mix phx.routes MyAppWeb.Router.LocalizedRoutes
```

This shows all generated localized routes with their paths, verbs, and controller actions.

## Acknowledgements

> #### Attribution {: .info}
>
> `Localize.Routes` is based on `ex_cldr_routes` which was inspired by the work originally done by [Bart Otten](https://github.com/BartOtten) on `PhxAltRoutes` — which has evolved to the much enhanced [Routex](https://hex.pm/packages/routex). Users seeking a more comprehensive and extensible localized routing solution should consider [Routex](https://hex.pm/packages/routex) as an alternative to `Localize.Routes`.
