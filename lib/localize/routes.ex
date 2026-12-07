defmodule Localize.Routes do
  @moduledoc """
  Compile-time route localization for Phoenix routers.

  When `use`d, this module provides a `localize/1` macro that wraps standard Phoenix route macros such as `get/3`, `put/3` and `resources/3`, generating localized versions for each locale defined in a Gettext backend module.

  Path segments are translated at compile time using Gettext's `dgettext/3` with the `"routes"` domain. The translated paths are added to the standard Phoenix routing framework alongside the original routes.

  ### Configuration

  A Gettext backend module is required. Path segments (the parts between `/`) are translated at compile time. Therefore localization can only be applied to locales that are defined in a Gettext backend module.

  For example:

      defmodule MyApp.Router do
        use Phoenix.Router
        use Localize.Routes, gettext: MyApp.Gettext

        localize do
          get "/pages/:page", PageController, :show
          resources "/users", UserController
        end
      end

  ### Interpolating Locale Data

  A route may be defined with elements of the locale interpolated into it. These interpolations are specified using the normal `\#{}` interpolation syntax. However since route translation occurs at compile time only the following interpolations are supported:

  * `locale` will interpolate the CLDR locale name.

  * `language` will interpolate the language code.

  * `territory` will interpolate the territory code.

  ### Localized Live Routes

  Define localized `live` routes inside `localize_live_session/3` rather than `Phoenix.LiveView.Router.live_session/3`. It puts each locale's routes into their own live session, so a live navigation to another locale is a full page load in that locale.

  ### Locale prefixes

  `locale_prefix/2` takes the other approach: rather than a translated route for each locale, it declares a block's routes as written and under a `/:locale` parameter, so `/about` and `/fr/about` share one route and a language added at runtime needs no new one. It needs no Gettext backend and can be imported on its own.

  ### Localized Helpers

  A `LocalizedHelpers` module is generated at compile time. Assuming the router module is called `MyApp.Router` then the full name of the localized helper module is `MyApp.Router.LocalizedHelpers`.

  Localized helpers can be disabled by adding `helpers: false` to the `use Localize.Routes` line in your router module.

  ### Translations

  In order for routes to be localized, translations must be provided for each path segment. This translation is performed by `Gettext.dgettext/3` with the domain `"routes"`. Therefore for each configured locale, a `routes.po` file is required containing the path segment translations for that locale.

  """

  # Phoenix is an optional dependency. The route macros run while a
  # Phoenix router compiles, so Phoenix is there whenever these helpers are
  # called, but not always when this module is compiled.
  @compile {:no_warn_undefined, Phoenix.Naming}

  @domain "routes"
  @path_separator "/"
  @interpolate ":"

  @localizable_verbs [
    :resources,
    :get,
    :put,
    :patch,
    :post,
    :delete,
    :options,
    :head,
    :connect,
    :live
  ]

  # The localizable route macros that take a plug and its options, as
  # Phoenix's `get/3` does. Phoenix has no `get/2`.
  @plug_route_verbs [:get, :put, :patch, :post, :delete, :options, :head, :connect]

  # The route macros whose path `locale_prefix/2` checks, and those it
  # refuses in its block because declaring them twice is an error or
  # meaningless.
  @prefixable_verbs [
    :get,
    :post,
    :put,
    :patch,
    :delete,
    :options,
    :head,
    :connect,
    :trace,
    :live,
    :resources
  ]

  @refused_in_locale_prefix [
    :forward,
    :live_session,
    :locale_prefix,
    :localize,
    :localize_live_session
  ]

  @locale_prefix_options [:param]
  @param_name ~r/\A[a-z_][a-zA-Z0-9_]*\z/

  # Gettext locales that name no language, and so have no routes of their own.
  @meta_locales [:und, :"en-001"]

  @route_keys [:verb, :path, :plug, :plug_opts, :helper, :metadata]

  defmacro __using__(options) do
    gettext_backend = Keyword.fetch!(options, :gettext)
    helpers? = Keyword.get(options, :helpers, true)

    # Expand module aliases to atoms at compile time
    gettext_backend = Macro.expand(gettext_backend, __CALLER__)

    caller = __CALLER__.module

    Module.put_attribute(caller, :_helpers?, helpers?)
    Module.put_attribute(caller, :_gettext_backend, gettext_backend)
    warn_collapsed_gettext_locales(gettext_backend, __CALLER__)

    quote location: :keep do
      require Gettext.Macros
      import Localize.Routes, only: :macros
      @before_compile Localize.Routes
    end
  end

  @doc false
  def localizable_verbs do
    @localizable_verbs
  end

  @doc false
  defmacro __before_compile__(env) do
    alias Localize.Routes.LocalizedHelpers
    generate_helpers? = Module.get_attribute(env.module, :_helpers?)

    routes =
      env.module
      |> Module.get_attribute(:phoenix_routes)
      |> Enum.reverse()

    localized_routes = Localize.Routes.routes(routes)
    forwards = Module.get_attribute(env.module, :phoenix_forwards)

    Module.delete_attribute(env.module, :phoenix_routes)
    Module.register_attribute(env.module, :phoenix_routes, [])

    Module.put_attribute(
      env.module,
      :phoenix_routes,
      Localize.Routes.delete_original_path(routes)
    )

    # `Phoenix.Router.Route.exprs/1` gained a second argument in later
    # Phoenix releases. `apply/3` is what lets one build support both
    # arities — a direct call to the absent one would not compile.
    routes_with_exprs =
      if function_exported?(Phoenix.Router.Route, :exprs, 2) do
        # credo:disable-for-next-line Credo.Check.Refactor.Apply
        Enum.map(routes, &{&1, apply(Phoenix.Router.Route, :exprs, [&1, forwards])})
      else
        # credo:disable-for-next-line Credo.Check.Refactor.Apply
        Enum.map(routes, &{&1, apply(Phoenix.Router.Route, :exprs, [&1])})
      end

    if generate_helpers? do
      helpers_moduledoc = Module.get_attribute(env.module, :helpers_moduledoc)
      LocalizedHelpers.define(env, routes_with_exprs, docs: helpers_moduledoc)
    end

    quote location: :keep do
      defmodule LocalizedRoutes do
        @moduledoc """
        This module exists only to host route definitions.

        Localised routes can be printed by leveraging
        the `phx.routes` mix task.  For example:

            % mix phx.routes #{inspect(__MODULE__)}

        """

        def __routes__ do
          unquote(Macro.escape(localized_routes))
        end

        # `mix phx.routes` renders through `Phoenix.Router.ConsoleFormatter`,
        # which calls `formatted_routes/1` and `__helpers__/0` on whatever
        # module it is given. This module only hosts route definitions — it
        # is not a router and gets none of `Phoenix.Router`'s callbacks — so
        # both are defined here. `__formatted_routes__/1` postdates Phoenix
        # 1.7, which this library still supports, hence the export check
        # rather than a direct call that would warn on the older release.
        def formatted_routes(_options) do
          # `Code.ensure_loaded?/1` first: `function_exported?/3` answers
          # false for a module that merely has not been loaded yet, which
          # would silently fall back to the raw routes — and those lack
          # the `:label` the formatter expects.
          if Code.ensure_loaded?(Phoenix.Router) and
               function_exported?(Phoenix.Router, :__formatted_routes__, 1) do
            # credo:disable-for-next-line Credo.Check.Refactor.Apply
            apply(Phoenix.Router, :__formatted_routes__, [__MODULE__])
          else
            __routes__()
          end
        end

        # Delegated so the helper column matches the router these routes
        # were generated from.
        def __helpers__ do
          unquote(env.module).__helpers__()
        end
      end
    end
  end

  @doc false
  def delete_original_path(routes) do
    Enum.map(routes, fn route ->
      private = Map.delete(route.private, :original_path)
      Map.put(route, :private, private)
    end)
  end

  @doc """
  Generates localised routes for each locale defined in the
  configured Gettext backend.

  The block's path segments are translated at compile time with the
  `"routes"` domain of the Gettext backend given to
  `use Localize.Routes`, once for each of its locales.

  ### Arguments

  * `block` is the routes to localize, in a `do` block: `get/3`,
    `post/3`, `resources/3`, `live/3` and the other route macros.

  ### Returns

  * The block's routes, declared once for each locale of the Gettext
    backend, in the router that calls it.

  ### Examples

      localize do
        get "/pages/:page", PageController, :show
        resources "/users", UsersController
      end

  """
  defmacro localize(block)

  defmacro localize(do: {:__block__, meta, routes}) do
    translated_routes =
      for route <- routes do
        quote location: :keep do
          localize(do: unquote(route))
        end
      end

    {:__block__, meta, translated_routes}
  end

  defmacro localize(do: route) do
    gettext_backend = Module.get_attribute(__CALLER__.module, :_gettext_backend)

    # `localize/2` takes the locale ids a router names, as it is written.
    locale_ids =
      gettext_backend
      |> locales_from_gettext()
      |> Enum.map(& &1.matched_locale_id)

    quote location: :keep do
      require unquote(gettext_backend)
      localize(unquote(locale_ids), do: unquote(route))
    end
  end

  @doc """
  Generates localised routes for each locale provided.

  The block's path segments are translated at compile time with the
  `"routes"` domain of the Gettext backend given to
  `use Localize.Routes`, once for each locale given.

  ### Arguments

  * `locale_ids` is a list of locale identifiers, or a single locale
    identifier, as atoms or strings.

  * `block` is the routes to localize, in a `do` block: `get/3`,
    `post/3`, `resources/3`, `live/3` and the other route macros.

  ### Returns

  * The block's routes, declared once for each locale given, in the
    router that calls it.

  ### Examples

      localize [:en, :fr] do
        get "/pages/:page", PageController, :show
        resources "/users", UsersController
      end

  """
  defmacro localize(locale_ids, block)

  defmacro localize(locale_ids, do: {:__block__, meta, routes})
           when is_list(locale_ids) do
    translated_routes =
      for route <- routes do
        quote location: :keep do
          localize(unquote(locale_ids), do: unquote(route))
        end
      end

    {:__block__, meta, translated_routes}
  end

  defmacro localize(locale_ids, do: route) when is_list(locale_ids) do
    gettext_backend = Module.get_attribute(__CALLER__.module, :_gettext_backend)

    routes =
      locale_ids
      |> Enum.map(&localized_route(&1, route, gettext_backend))
      |> Enum.reject(&is_nil/1)
      |> Enum.uniq_by(&canonical_route/1)

    if match?({:live, _, _}, route) and length(routes) > 1 do
      warn_live_route(route, __CALLER__)
    end

    routes
  end

  # Single locale (string or atom) - wrap in list
  defmacro localize(locale, do: block) when is_binary(locale) or is_atom(locale) do
    quote location: :keep do
      localize([unquote(locale)], do: unquote(block))
    end
  end

  defmacro localize(locale, do: {:__block__, meta, routes}) do
    translated_routes =
      for route <- routes do
        quote location: :keep do
          localize(unquote(locale), do: unquote(route))
        end
      end

    {:__block__, meta, translated_routes}
  end

  defmacro localize(locale, do: route) do
    quote location: :keep do
      localize(unquote(locale), unquote(route))
    end
  end

  # Rewrite nested resources; guard against infinite recursion
  defmacro localize(locale, {:resources, _, [path, controller, [do: {fun, _, _}] = nested]})
           when fun != :localize do
    nested = localize_nested_resources(locale, nested)

    quote location: :keep do
      localize unquote(locale) do
        resources unquote(path), unquote(controller) do
          unquote(nested)
        end
      end
    end
  end

  defmacro localize(
             locale,
             {:resources, _, [path, controller, options, [do: {fun, _, _}] = nested]}
           )
           when fun != :localize do
    nested = localize_nested_resources(locale, nested)

    quote location: :keep do
      localize unquote(locale) do
        resources unquote(path), unquote(controller), unquote(options) do
          unquote(nested)
        end
      end
    end
  end

  # A route that names a plug and no options, `get "/path", Controller`, is
  # refused as Phoenix refuses it: without them, the locale's route options
  # would be taken as the plug's options.
  defmacro localize({_locale, _gettext_locale}, {verb, meta, [path, plug]})
           when verb in @plug_route_verbs do
    raise CompileError,
      file: __CALLER__.file,
      line: Keyword.get(meta, :line, __CALLER__.line),
      description:
        "#{verb} #{Macro.to_string(path)}, #{Macro.to_string(plug)} has no plug options. " <>
          "A route in localize/1 takes them as Phoenix's #{verb}/3 does, " <>
          "such as #{verb} #{Macro.to_string(path)}, #{Macro.to_string(plug)}, :index"
  end

  # Do the actual translations - locale is {%LanguageTag{}, gettext_locale_string}
  defmacro localize({locale, gettext_locale}, {verb, meta, [path | args]})
           when verb in @localizable_verbs do
    gettext_backend = Module.get_attribute(__CALLER__.module, :_gettext_backend)
    do_localize(:private, {locale, gettext_locale}, gettext_backend, {verb, meta, [path | args]})
  end

  # If the verb is unsupported for localization
  defmacro localize(_locale, {verb, _meta, [path | args]}) do
    {args, []} = Code.eval_quoted(args)
    args = Enum.map_join(args, ", ", &inspect/1)

    raise ArgumentError,
          """
          Invalid route for localization: #{verb} #{inspect(path)}, #{inspect(args)}
          Allowed localizable routes are #{inspect(@localizable_verbs)}
          """
  end

  @doc """
  Defines one LiveView live session per locale, each holding that locale's localized routes.

  A live navigation mounts the next LiveView over the existing socket: no plug runs, the root layout (`<html lang>`, hreflang links) is not rendered again, and the `on_mount` callbacks receive the session of the page the navigation started from. So a live navigation from `/en/video` to `/fr/vidéo` would render the French route in English.

  LiveView performs a full page load whenever a navigation crosses from one live session into another. This macro puts each locale's routes into their own live session, so a navigation to another locale reloads the page and runs the plug pipeline, while navigation within one locale stays live. Each live session also sets the locale in the LiveView session under the key `"#{Localize.Plug.PutLocale.session_key()}"`, so an `on_mount` callback that calls `Localize.Plug.put_locale_from_session/2` sets the locale of the route being mounted.

  ### Arguments

  * `name` is an atom naming the live session. Each locale's live session is named `:"\#{name}_\#{locale}"`, for example `:default_fr`.

  * `options` is a keyword list of options passed to `Phoenix.LiveView.Router.live_session/3`.

  * `block` holds the routes. Every route in it must be inside a `localize/1` or `localize/2` block, since any other route would be defined once per locale. `scope/2` and `pipe_through/1` may be used as usual.

  ### Options

  * `:on_mount`, `:layout` and `:root_layout` are passed to each live session unchanged.

  * `:session` is a map or a `{module, function, args}` tuple, as for `Phoenix.LiveView.Router.live_session/3`. The locale of each live session is added to the session it produces.

  * `:session_key` is the key the locale is added under, the `:session_key` given to `Localize.Plug.PutLocale` and to `Localize.Plug.put_locale_from_session/2`. It is not passed to `Phoenix.LiveView.Router.live_session/3`. The default is `"#{Localize.Plug.PutLocale.session_key()}"`.

  ### Returns

  * One `Phoenix.LiveView.Router.live_session/3` definition per locale known to the Gettext backend, each holding the block's routes for that locale.

  * Raises `ArgumentError` at compile time when `options` is not a keyword list, when `:session_key` is not a non-empty string, or when a route in the block is not inside a `localize` block.

  ### Examples

      localize_live_session :default, on_mount: [MyAppWeb.LocaleLive] do
        scope "/", MyAppWeb do
          localize do
            live "/\#{locale}/video", VideoLive
            live "/\#{locale}/audio", AudioLive
          end
        end
      end

  Live routes that are not localized belong in a separate `live_session/3`. A navigation between them and a localized route is then a full page load.

  """
  @doc since: "1.2.0"
  defmacro localize_live_session(name, options \\ [], block)

  defmacro localize_live_session(name, options, do: block) when is_atom(name) do
    gettext_backend = Module.get_attribute(__CALLER__.module, :_gettext_backend)

    if not Keyword.keyword?(options) do
      raise ArgumentError,
            "localize_live_session/3 expects its options as a keyword list, got: " <>
              Macro.to_string(options)
    end

    {session_key, options} =
      Keyword.pop(options, :session_key, Localize.Plug.PutLocale.session_key())

    if not (is_binary(session_key) and byte_size(session_key) > 0) do
      raise ArgumentError,
            "localize_live_session/3 expects :session_key to be a non-empty string, got: " <>
              Macro.to_string(session_key)
    end

    live_sessions =
      for locale <- locales_from_gettext(gettext_backend),
          match?({:ok, _}, Localize.Locale.gettext_locale_id(locale, gettext_backend)) do
        # The session's name and its `localize` blocks take the locale id,
        # as a router writes it.
        locale_id = locale.matched_locale_id
        session_locale = Localize.LanguageTag.to_string(locale)

        session =
          quote do
            {Localize.Routes, :__live_session__,
             [
               unquote(session_locale),
               unquote(Keyword.get(options, :session)),
               unquote(session_key)
             ]}
          end

        quote location: :keep do
          require Phoenix.LiveView.Router

          Phoenix.LiveView.Router.live_session unquote(:"#{name}_#{locale_id}"),
                                               unquote(Keyword.put(options, :session, session)) do
            unquote(restrict_to_locale(block, locale_id))
          end
        end
      end

    {:__block__, [], live_sessions}
  end

  @doc """
  Declares the routes of a block twice: as written, and under a locale prefix.

  The block's routes are declared as written and again in a `scope "/:locale"`, so `/about` and `/fr/about` are both routes, with `"fr"` in the `"locale"` path parameter. Placed inside a `Phoenix.LiveView.Router.live_session/3`, both copies are in one live session, so a LiveView connects to either address, patches within it, and navigates live to the same page in another language. The locale is a parameter rather than a route of its own, so a language added at runtime needs no new route, and `~p"/about"` and `~p"/\#{locale}/about"` are both verified.

  A router that does not `use Localize.Routes` imports the macro, adding `locale_prefix: 2` when it passes options:

      import Localize.Routes, only: [locale_prefix: 1]

  The router decides nothing about the locale. `Localize.Plug.PutLocale` with the `:path` source, or `:path_prefix`, reads it; `Localize.Routes.Prefix.target/3` decides whether `/en/about` is redirected to `/about`; and the parameter can capture a segment that is not a locale, such as `blog` in `/blog/about`, which the application should answer with a `404`.

  ### Arguments

  * `options` is a keyword list of options.

  * `block` is the routes to declare, in a `do` block.

  ### Options

  * `:param` is the name of the path parameter holding the locale. The default is `"locale"`, the parameter `Localize.Plug.PutLocale` reads by default.

  ### Returns

  * The block's routes, declared as written and under the locale prefix, in the router that calls it.

  ### Restrictions

  Phoenix answers a request with the first route that matches it, so the prefixed copies are checked at compile time, and an `ArgumentError` is raised for:

  * **A route or scope whose first segment is dynamic**, such as `/:category/:slug` or `/*path`. Its prefixed copy overlaps it: `/fr/shoes` is a category or a locale, whichever is declared first. Give the route a literal first segment, or declare it outside the block. A catch-all route, as a CMS has, needs no prefixed copy, since `/*path` already matches `/fr/about`.

  * **`forward/4`**, since Phoenix forwards to a plug only once; and **`live_session/3`**, since a live session cannot be declared twice: place the block inside the live session instead. Nested `locale_prefix/2` and `localize/1` blocks are refused too.

  A path that is not a literal string, such as a module attribute, is not checked.

  The prefixed copies match more than the addresses they were written for, since a segment that is not a locale is still a value of the parameter. Verified routes are checked against them too, so with `/` in the block, its copy `/:locale` matches any path of one segment, and a mistyped `~p"/abuot"` is not reported. And they match addresses meant for routes declared after the block: with `/about` in the block, `/:locale/about` matches `/help/about` before a later `get "/help/about"` is reached. Each such later route is reported with a compile-time warning naming the copy that matches first and a path both match; declare it before the block, or give it a path the copies cannot match.

  ### Examples

      live_session :default,
        on_mount: [Localize.Live.LocalePrefix],
        session: {Localize.Live.LocalePrefix, :session, []} do
        locale_prefix do
          live "/", HomeLive
          live "/about", AboutLive
          live "/products/:id", ProductLive
        end
      end

  """
  @doc since: "1.5.0"
  defmacro locale_prefix(options \\ [], block)

  defmacro locale_prefix(options, do: block) do
    param = locale_prefix_param!(options)
    check_locale_prefix_route!(block)
    register_shadowing_check(__CALLER__.module)

    quote location: :keep do
      require Phoenix.Router

      unquote(block)

      route_count = Localize.Routes.__route_count__(__MODULE__)

      Phoenix.Router.scope unquote("/:" <> param) do
        unquote(block)
      end

      @localize_locale_prefix_copies Localize.Routes.__routes_since__(__MODULE__, route_count)
    end
  end

  # The prefixed copies of each block are recorded, and once the router's
  # routes are all declared they are compared with the routes after them.
  defp register_shadowing_check(module) do
    if not Module.has_attribute?(module, :localize_locale_prefix_copies) do
      Module.register_attribute(module, :localize_locale_prefix_copies, accumulate: true)

      Module.put_attribute(
        module,
        :before_compile,
        {Localize.Routes, :__check_locale_prefix_shadowing__}
      )
    end
  end

  @doc false
  def __route_count__(module) do
    module
    |> Module.get_attribute(:phoenix_routes, [])
    |> length()
  end

  # `@phoenix_routes` accumulates, newest first.
  @doc false
  def __routes_since__(module, count) do
    routes = Module.get_attribute(module, :phoenix_routes, [])
    Enum.take(routes, length(routes) - count)
  end

  @doc false
  # Warns of each route declared after a `locale_prefix/2` block that a
  # prefixed copy matches some of the requests for: Phoenix answers with the
  # first route that matches, so those requests never reach it. A route that
  # is itself a prefixed copy is not reported, since its overlap with an
  # earlier copy is the same as that of the routes they copy, which is the
  # application's own ordering.
  defmacro __check_locale_prefix_shadowing__(env) do
    copies =
      env.module
      |> Module.get_attribute(:localize_locale_prefix_copies, [])
      |> List.flatten()
      |> MapSet.new(&route_key/1)

    env.module
    |> Module.get_attribute(:phoenix_routes, [])
    |> Enum.reverse()
    |> shadowed_routes(copies)
    |> Enum.each(fn {route, copy} ->
      location = Keyword.put(Macro.Env.location(env), :line, route.line)
      IO.warn(shadowing_warning(route, copy), location)
    end)

    nil
  end

  defp shadowed_routes(routes, copies) do
    {_copies_seen, shadowed} =
      Enum.reduce(routes, {[], []}, fn route, {seen, shadowed} ->
        shadow_step(route, MapSet.member?(copies, route_key(route)), seen, shadowed)
      end)

    Enum.reverse(shadowed)
  end

  # A route is known by where and how it was declared, so the check does not
  # depend on whether another `@before_compile` hook rewrote its private
  # data first.
  defp route_key(route) do
    {route.verb, route.path, route.kind, route.hosts, route.line}
  end

  defp shadow_step(route, true = _copy?, seen, shadowed) do
    {[route | seen], shadowed}
  end

  defp shadow_step(route, false = _copy?, seen, shadowed) do
    copy = Enum.find(Enum.reverse(seen), &shadows?(&1, route))

    if is_nil(copy) do
      {seen, shadowed}
    else
      {seen, [{route, copy} | shadowed]}
    end
  end

  defp shadows?(copy, route) do
    same_verb?(copy.verb, route.verb) and same_host?(copy.hosts, route.hosts) and
      overlap?(segments(copy), segments(route))
  end

  defp same_verb?(verb, verb) do
    true
  end

  defp same_verb?(copy_verb, route_verb) do
    copy_verb == :* or route_verb == :*
  end

  defp same_host?([], _hosts) do
    true
  end

  defp same_host?(_hosts, []) do
    true
  end

  defp same_host?(copy_hosts, route_hosts) do
    Enum.any?(copy_hosts, &(&1 in route_hosts))
  end

  # A forward answers every path below its own.
  defp segments(%{kind: :forward, path: path}) do
    String.split(path, "/", trim: true) ++ ["*forward"]
  end

  defp segments(%{path: path}) do
    String.split(path, "/", trim: true)
  end

  # Whether some path is matched by both lists of segments.
  defp overlap?([], []) do
    true
  end

  defp overlap?(["*" <> _glob | _rest], _segments) do
    true
  end

  defp overlap?(_segments, ["*" <> _glob | _rest]) do
    true
  end

  defp overlap?([":" <> _param | copy_rest], [_segment | route_rest]) do
    overlap?(copy_rest, route_rest)
  end

  defp overlap?([_segment | copy_rest], [":" <> _param | route_rest]) do
    overlap?(copy_rest, route_rest)
  end

  defp overlap?([segment | copy_rest], [segment | route_rest]) do
    overlap?(copy_rest, route_rest)
  end

  defp overlap?(_copy_segments, _route_segments) do
    false
  end

  defp shadowing_warning(route, copy) do
    example = example_path(segments(copy), segments(route))

    "#{route_label(route)} is not reached for some requests: #{route_label(copy)}, " <>
      "declared before it by locale_prefix/2, matches them first, such as #{example}. " <>
      "Declare it before the locale_prefix block, or give it a path the prefixed routes cannot match."
  end

  defp route_label(%{kind: :forward, path: path}) do
    "forward #{path}"
  end

  defp route_label(%{verb: verb, path: path}) do
    "#{verb} #{path}"
  end

  # A path both routes match, with a literal segment where either has one.
  defp example_path(copy_segments, route_segments) do
    copy_segments
    |> example_segments(route_segments, [])
    |> Enum.reverse()
    |> then(&("/" <> Enum.join(&1, "/")))
  end

  defp example_segments([], [], acc) do
    acc
  end

  defp example_segments(["*" <> _glob | _rest], _route_segments, acc) do
    acc
  end

  defp example_segments(_copy_segments, ["*" <> _glob | _rest], acc) do
    acc
  end

  defp example_segments([copy_segment | copy_rest], [route_segment | route_rest], acc) do
    example_segments(copy_rest, route_rest, [example_segment(copy_segment, route_segment) | acc])
  end

  defp example_segments(_copy_segments, _route_segments, acc) do
    acc
  end

  defp example_segment(":" <> _param, ":" <> _other) do
    "x"
  end

  defp example_segment(":" <> _param, segment) do
    segment
  end

  defp example_segment(segment, _route_segment) do
    segment
  end

  defp locale_prefix_param!(options) do
    if not Keyword.keyword?(options) do
      raise ArgumentError,
            "locale_prefix/2 expects its options as a keyword list, got: " <>
              Macro.to_string(options)
    end

    case Keyword.keys(options) -- @locale_prefix_options do
      [] ->
        :ok

      unknown ->
        raise ArgumentError,
              "locale_prefix/2 takes the options #{inspect(@locale_prefix_options)}, got: " <>
                inspect(unknown)
    end

    param = Keyword.get(options, :param, "locale")

    if not (is_binary(param) and Regex.match?(@param_name, param)) do
      raise ArgumentError,
            "locale_prefix/2 expects :param to be a parameter name such as \"locale\", got: " <>
              Macro.to_string(param)
    end

    param
  end

  # Each route of a `locale_prefix/2` block, and each scope that does not
  # give its routes a literal first segment, is checked for a dynamic first
  # segment. A scope with one, such as `scope "/admin"`, gives every route
  # in it a literal first segment, so its routes are not checked.
  defp check_locale_prefix_route!({:__block__, _meta, expressions}) do
    Enum.each(expressions, &check_locale_prefix_route!/1)
  end

  defp check_locale_prefix_route!({:scope, _meta, [_ | _] = arguments}) do
    {leading, [last]} = Enum.split(arguments, -1)
    path = scope_path(leading)
    check_first_segment!(:scope, path)

    if first_segment(path) == :none do
      check_locale_prefix_route!(scope_block(last))
    end
  end

  defp check_locale_prefix_route!({:match, _meta, [_verb, path | _rest]}) do
    check_first_segment!(:match, path)
  end

  defp check_locale_prefix_route!({verb, _meta, [path | _rest]})
       when verb in @prefixable_verbs do
    check_first_segment!(verb, path)
  end

  defp check_locale_prefix_route!({refused, _meta, arguments})
       when refused in @refused_in_locale_prefix and is_list(arguments) do
    raise ArgumentError, refused_in_locale_prefix(refused)
  end

  defp check_locale_prefix_route!(_expression) do
    :ok
  end

  defp scope_path([path | _rest]) when is_binary(path) do
    path
  end

  defp scope_path([options | _rest]) when is_list(options) do
    Keyword.get(options, :path, "/")
  end

  defp scope_path([]) do
    "/"
  end

  defp scope_path(_leading) do
    :unknown
  end

  defp scope_block(last) when is_list(last) do
    Keyword.get(last, :do)
  end

  defp scope_block(_last) do
    nil
  end

  defp check_first_segment!(verb, path) do
    case first_segment(path) do
      {:dynamic, segment} ->
        raise ArgumentError,
              "locale_prefix/2 cannot declare #{verb} #{inspect(path)} under a locale prefix: " <>
                "its first segment #{segment} is dynamic, so its prefixed copy overlaps it, " <>
                "and /fr/... would be read as either. Give it a literal first segment, " <>
                "or declare it outside the locale_prefix block."

      _literal_or_none ->
        :ok
    end
  end

  # `:none` for the root of a path or one that is not a literal string,
  # which is not checked.
  defp first_segment(path) when is_binary(path) do
    segment =
      path
      |> String.split("/", trim: true)
      |> List.first()

    classify_segment(segment)
  end

  defp first_segment(_path) do
    :unknown
  end

  defp classify_segment(nil) do
    :none
  end

  defp classify_segment(":" <> _name = segment) do
    {:dynamic, segment}
  end

  defp classify_segment("*" <> _name = segment) do
    {:dynamic, segment}
  end

  defp classify_segment(_segment) do
    :literal
  end

  defp refused_in_locale_prefix(:forward) do
    "locale_prefix/2 cannot declare forward/4 in its block: Phoenix forwards to a plug only once. " <>
      "Declare it outside the block."
  end

  defp refused_in_locale_prefix(:live_session) do
    "locale_prefix/2 cannot declare a live_session in its block, which would declare it twice. " <>
      "Place the locale_prefix block inside the live_session instead."
  end

  defp refused_in_locale_prefix(macro) do
    "locale_prefix/2 cannot declare #{macro} in its block. Declare it outside the block."
  end

  @doc false
  # The session of a live session made by `localize_live_session/3`:
  # the caller's own `:session`, if any, with the locale added.
  def __live_session__(conn, locale, session, session_key) do
    session =
      case session do
        {module, function, args} -> apply(module, function, [conn | args])
        %{} = session -> session
        nil -> %{}
      end

    Map.put(session, session_key, locale)
  end

  # Expands one locale into a `localize/2` call carrying both the
  # resolved language tag and its Gettext locale. A locale with no
  # Gettext translations is warned about and skipped; an invalid locale
  # identifier is a mistake in the router and raises.
  defp localized_route(locale_id, route, gettext_backend) do
    case Localize.validate_locale(locale_id) do
      {:ok, locale} -> gettext_localized_route(locale, locale_id, route, gettext_backend)
      {:error, exception} -> raise exception
    end
  end

  defp gettext_localized_route(locale, locale_id, route, gettext_backend) do
    case Localize.Locale.gettext_locale_id(locale, gettext_backend) do
      {:ok, gettext_locale} ->
        quote do
          localize(
            {unquote(Macro.escape(locale)), unquote(gettext_locale)},
            unquote(route)
          )
        end

      {:error, _reason} ->
        warn_no_gettext_locale(locale_id, route)
    end
  end

  defp do_localize(field, {locale, gettext_locale}, gettext_backend, {verb, meta, [path | args]}) do
    locale = eval_locale(locale)

    {original_path, _} =
      path
      |> escape_interpolation()
      |> Code.eval_quoted()

    translated_path =
      path
      |> interpolate(locale)
      |> combine_string_segments()
      |> :erlang.iolist_to_binary()
      |> translate_path(gettext_locale, gettext_backend)

    args =
      add_to_route(args, field, :localize_locale, locale)
      |> add_to_route(:private, :original_path, original_path)
      |> add_to_route(:private, :localize_gettext_locale, gettext_locale)
      |> localise_helper(verb, gettext_locale)

    quote location: :keep do
      unquote({verb, meta, [translated_path | args]})
    end
  end

  defp eval_locale({:%{}, _, _} = ast) do
    {locale, []} = Code.eval_quoted(ast)
    locale
  end

  defp eval_locale(%Localize.LanguageTag{} = locale) do
    locale
  end

  defp localize_nested_resources(locale, nested) do
    Macro.postwalk(nested, fn
      {:resources, _, [_path, _meta, _args, [do: {:resources, _, _}]]} = resources ->
        quote location: :keep do
          localize unquote(locale) do
            unquote(resources)
          end
        end

      {:resources, _, [_path, _meta, [do: {:resources, _, _}]]} = resources ->
        quote location: :keep do
          localize unquote(locale) do
            unquote(resources)
          end
        end

      {:resources, _, _} = route ->
        quote location: :keep do
          localize(unquote(locale), unquote(route))
        end

      other ->
        other
    end)
  end

  @doc false
  # The language tags of the backend's Gettext locales, one for each locale
  # id, in the backend's order. Gettext names its locales as strings, so they
  # are validated here, and the tag of each locale id is what the router
  # macros carry into the routes they generate.
  def locales_from_gettext(gettext_backend) do
    gettext_backend
    |> Gettext.known_locales()
    |> Enum.map(&Localize.validate_locale/1)
    |> Enum.filter(fn
      {:ok, %{matched_locale_id: id}} when id not in @meta_locales -> true
      _ -> false
    end)
    # Two Gettext locales ("it", "it_CH") that resolve to one locale id
    # ("it-CH") share its one route tag; `__using__/1` warns of them.
    |> Enum.map(fn {:ok, locale} -> locale.matched_locale_id end)
    |> Enum.uniq()
    |> Enum.map(&Localize.validate_locale/1)
    |> Enum.map(fn {:ok, locale} -> locale end)
  end

  @doc false
  # The locale whose localized routes serve `locale`: `locale` itself
  # when routes exist for it, otherwise the default locale, otherwise the
  # first locale that has routes. A locale can be valid without routes
  # when it is supported but has no Gettext translations, and
  # `Localize.Plug.PutLocale` accepts such a locale. This runs on the
  # render path for every `~q` link and localized helper, so an invalid
  # locale falls back like one without routes rather than raising.
  #
  # A language tag is trusted as it stands, so a tag whose locale has no
  # routes falls back without being validated again; a string or an atom,
  # as `path_for/2` and `url_for/2` accept, is validated once and re-enters
  # with the tag.
  #
  # `route_locales` are the tags of the locales that have routes, in Gettext
  # order, as `locales_from_gettext/1` gives them to the generated code.
  def route_locale(%Localize.LanguageTag{matched_locale_id: id} = locale, route_locales)
      when not is_nil(id) do
    if routed?(id, route_locales) do
      locale
    else
      fallback_route_locale(route_locales)
    end
  end

  def route_locale(locale, route_locales) do
    case Localize.validate_locale(locale) do
      {:ok, tag} -> route_locale(tag, route_locales)
      {:error, _invalid} -> fallback_route_locale(route_locales)
    end
  end

  defp fallback_route_locale(route_locales) do
    default = Localize.default_locale()

    cond do
      routed?(default.matched_locale_id, route_locales) -> default
      match?([_ | _], route_locales) -> hd(route_locales)
      true -> default
    end
  end

  defp routed?(locale_id, route_locales) do
    Enum.any?(route_locales, &(&1.matched_locale_id == locale_id))
  end

  @doc false
  def interpolate_and_translate_path(path, locale, gettext_backend) do
    {:ok, gettext_locale} = Localize.Locale.gettext_locale_id(locale, gettext_backend)

    path
    |> interpolate(locale)
    |> translate_path_now(locale, gettext_locale, gettext_backend)
    |> merge_literal_segments()
  end

  @doc false
  def interpolate(path, locale) do
    Macro.prewalk(path, fn
      # Replace the whole `::binary` wrapper, not merely the
      # `Kernel.to_string/1` call inside it. Substituting only the inner
      # call leaves `<<"/", "en"::binary, "/users">>`, and Phoenix's route
      # verifier matches a dynamic segment only as a `::binary` around a
      # `Kernel.to_string/1` call — a literal inside one matches none of
      # its clauses and reaches the catch-all that raises "a dynamic ~p
      # interpolation must follow a static segment".
      {:"::", _meta, [{{:., _, [Kernel, :to_string]}, _, [{token, _, _}]}, {:binary, _, _}]}
      when token in [:locale, :language, :territory] ->
        interpolated_value(token, locale)

      # The same tokens unwrapped, for callers that walk a path fragment
      # rather than a whole binary construction.
      {{:., _, [Kernel, :to_string]}, _, [{token, _, _}]}
      when token in [:locale, :language, :territory] ->
        interpolated_value(token, locale)

      other ->
        other
    end)
  end

  # A route is compiled for each of the router's locales, each one a
  # validated tag, so a segment that cannot be written is a compile error.
  defp interpolated_value(:locale, locale) do
    url_segment!(locale, :matched_locale_id)
  end

  defp interpolated_value(part, locale) when part in [:language, :territory] do
    url_segment!(locale, part)
  end

  defp url_segment!(locale, part) do
    case Localize.LanguageTag.url_segment(locale, part) do
      {:ok, segment} ->
        segment

      {:error, exception} ->
        raise ArgumentError,
              "cannot write the #{inspect(part)} of #{inspect(locale)} as a route segment: " <>
                Exception.message(exception)
    end
  end

  # Folds adjacent literal segments into one binary, leaving genuine
  # runtime interpolations untouched. Once a locale token has been
  # substituted the path holds consecutive literals — `["/", "en",
  # "/users"]` — and Phoenix accepts a static segment only when it begins
  # with "/", so the pieces have to be joined into `["/en/users"]` before
  # `sigil_p` sees them.
  defp merge_literal_segments({:<<>>, meta, segments}) do
    {:<<>>, meta, merge_literals(segments)}
  end

  defp merge_literals([first, second | rest]) when is_binary(first) and is_binary(second) do
    merge_literals([first <> second | rest])
  end

  defp merge_literals([segment | rest]) do
    [segment | merge_literals(rest)]
  end

  defp merge_literals([]) do
    []
  end

  @doc false
  # Only literal path segments are translated. Once a query or fragment
  # begins, the rest of the route, including later literal segments, is
  # left as is. Code inside `#{...}` is never walked.
  def translate_path_now({:<<>>, meta, segments}, locale, gettext_locale, gettext_backend) do
    {segments, _in_query?} =
      Enum.map_reduce(segments, false, fn
        segment, false when is_binary(segment) ->
          translate_segment_now(locale, gettext_locale, gettext_backend, segment)

        segment, in_query? ->
          {segment, in_query?}
      end)

    {:<<>>, meta, segments}
  end

  defp translate_segment_now(_locale, _gettext_locale, _backend, @interpolate <> _rest = segment) do
    {segment, false}
  end

  defp translate_segment_now(locale, gettext_locale, gettext_backend, segment) do
    case :binary.match(segment, ["?", "#"]) do
      :nomatch ->
        {translate_segment_parts(segment, locale, gettext_locale, gettext_backend), false}

      {start, _length} ->
        {path, query} = :erlang.split_binary(segment, start)
        {translate_segment_parts(path, locale, gettext_locale, gettext_backend) <> query, true}
    end
  end

  defp translate_segment_parts(path, locale, gettext_locale, gettext_backend) do
    path
    |> String.split("/")
    |> Enum.map_join("/", &translate_segment_part(&1, locale, gettext_locale, gettext_backend))
  end

  defp translate_segment_part("", _locale, _gettext_locale, _backend) do
    ""
  end

  defp translate_segment_part(":locale", locale, _gettext_locale, _backend) do
    url_segment!(locale, :matched_locale_id)
  end

  defp translate_segment_part(":territory", locale, _gettext_locale, _backend) do
    url_segment!(locale, :territory)
  end

  defp translate_segment_part(":language", locale, _gettext_locale, _backend) do
    url_segment!(locale, :language)
  end

  defp translate_segment_part(part, _locale, gettext_locale, gettext_backend) do
    Gettext.put_locale(gettext_backend, gettext_locale)
    Gettext.dgettext(gettext_backend, @domain, part)
  end

  # Since we are doing compile-time translation of the
  # path, the path needs to be a string (not an expression).
  # This function attempts to combine the segments and
  # raises an exception if a string cannot be created.

  defp combine_string_segments([]) do
    []
  end

  defp combine_string_segments(a) when is_binary(a) do
    [a]
  end

  defp combine_string_segments({:"::", _, [a, {:binary, _, _}]}) do
    [a]
  end

  defp combine_string_segments({:<<>>, _, [a | b]}) do
    [combine_string_segments(a) | combine_string_segments(b)]
  end

  defp combine_string_segments({:<>, _, [a, b]}) do
    [combine_string_segments(a), combine_string_segments(b)]
  end

  defp combine_string_segments([a | rest]) do
    [combine_string_segments(a) | combine_string_segments(rest)]
  end

  defp combine_string_segments(ast) do
    raise ArgumentError,
          """
          The path argument to a localized route must be a binary that can be resolved at compile time. Found:

          #{Macro.to_string(ast)}
          """
  end

  @doc false
  def translate_path(path, gettext_locale, gettext_backend) do
    path
    |> String.split(@path_separator)
    |> Enum.map(&translate_part(gettext_locale, gettext_backend, &1))
    |> reduce_parts()
  end

  defp translate_part(_locale, _backend, "" = part) do
    part
  end

  defp translate_part(_locale, _backend, @interpolate <> _rest = part) do
    part
  end

  defp translate_part(gettext_locale, gettext_backend, part) do
    domain = @domain

    quote do
      Gettext.put_locale(unquote(gettext_backend), unquote(gettext_locale))

      Gettext.Macros.dgettext_with_backend(
        unquote(gettext_backend),
        unquote(domain),
        unquote(part)
      )
    end
  end

  defp reduce_parts([]) do
    []
  end

  defp reduce_parts([a, b]) do
    {:<>, [], [a, {:<>, [], ["/", b]}]}
  end

  defp reduce_parts([a | b]) do
    {:<>, [], [a, {:<>, [], ["/", reduce_parts(b)]}]}
  end

  # Localise the helper name for a verb (except resources)
  defp localise_helper(args, verb, locale) when verb not in [:resources] do
    [{_aliases, _meta, controller} | _rest] = args
    configured_helper = get_option(args, :as)
    helper = helper_name(controller, locale, configured_helper)
    put_option(args, :as, String.to_atom(helper))
  end

  defp localise_helper(args, :resources, locale) do
    case args do
      [controller, options, do_block] ->
        {_aliases, _meta, controller_name} = controller
        configured_helper = get_option(args, :as)

        options =
          options
          |> Keyword.put(:name, name(controller_name))
          |> Keyword.put(:as, helper_name(controller_name, locale, configured_helper))

        [controller, options, do_block]

      [controller, _options] ->
        {_aliases, _meta, controller} = controller
        configured_helper = get_option(args, :as)
        helper = helper_name(controller, locale, configured_helper)
        put_option(args, :as, helper)
    end
  end

  defp name(controller) do
    Phoenix.Naming.resource_name(Module.concat(controller), "Controller")
  end

  defp helper_name(controller, locale, nil) do
    Phoenix.Naming.resource_name(Module.concat(controller), "Controller") <> "_" <> locale
  end

  defp helper_name(_controller, locale, configured_helper) do
    to_string(configured_helper) <> "_" <> locale
  end

  defp get_option([_controller, _action, options], field) do
    Keyword.get(options, field)
  end

  defp get_option([_controller, options], field) do
    Keyword.get(options, field)
  end

  defp put_option([controller, action, options], field, value) do
    [controller, action, [{field, value} | options]]
  end

  defp put_option([controller, options], field, value) do
    [controller, [{field, value} | options]]
  end

  defp warn_no_gettext_locale(locale_id, route) do
    {verb, _meta, [path, _controller | _args]} = route

    IO.warn(
      "No known gettext locale for #{inspect(locale_id)}. " <>
        "No #{inspect(locale_id)} localized routes will be generated " <>
        "for #{inspect(verb)} #{Macro.to_string(path)}",
      []
    )

    nil
  end

  # A localized live route in more than one locale, outside
  # `localize_live_session/3`: a live navigation between its locales
  # would keep the locale of the page it started from.
  defp warn_live_route(route, env) do
    {:live, _meta, [path | _args]} = route

    IO.warn(
      "live #{Macro.to_string(path)} is localized for more than one locale outside " <>
        "localize_live_session/3. A live navigation between its locales keeps the " <>
        "locale of the page it started from. Define it in localize_live_session/3.",
      Macro.Env.stacktrace(env)
    )
  end

  # Gettext locales that resolve to one locale id ("it" and "it_CH" to
  # "it-CH" when only "it-CH" is supported) share that locale's routes,
  # which are translated with the Gettext locale `gettext_locale_id/2`
  # picks for it. A visitor whose locale matches another of them ("it",
  # "it-IT") renders with that one instead. Warned once per router.
  defp warn_collapsed_gettext_locales(gettext_backend, env) do
    for {locale_id, [_, _ | _] = gettext_locales} <- gettext_locales_by_id(gettext_backend) do
      IO.warn(
        collapsed_gettext_locales_warning(gettext_backend, locale_id, gettext_locales),
        Macro.Env.stacktrace(env)
      )
    end

    :ok
  end

  # The backend's Gettext locales grouped by the locale id each resolves
  # to, in the backend's order. Locales that name no language are left
  # out, as `locales_from_gettext/1` leaves them out.
  defp gettext_locales_by_id(gettext_backend) do
    gettext_backend
    |> Gettext.known_locales()
    |> Enum.flat_map(fn gettext_locale ->
      case Localize.validate_locale(gettext_locale) do
        {:ok, %{matched_locale_id: id}} when id not in @meta_locales -> [{id, gettext_locale}]
        _other -> []
      end
    end)
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
  end

  defp collapsed_gettext_locales_warning(gettext_backend, locale_id, gettext_locales) do
    route_gettext_locale = route_gettext_locale(gettext_backend, locale_id)

    "Gettext locales #{inspect(gettext_locales)} of #{inspect(gettext_backend)} all resolve " <>
      "to the locale #{inspect(locale_id)}, so they share its routes, which are translated " <>
      "with #{inspect(route_gettext_locale)}. A request whose locale matches another of them " <>
      "renders its page with that Gettext locale but links with #{inspect(route_gettext_locale)}. " <>
      "Support a locale for each of them, or remove all but one from the backend."
  end

  defp route_gettext_locale(gettext_backend, locale_id) do
    with {:ok, locale} <- Localize.validate_locale(locale_id),
         {:ok, gettext_locale} <- Localize.Locale.gettext_locale_id(locale, gettext_backend) do
      gettext_locale
    end
  end

  # Rewrites the routes of a `localize_live_session/3` block for one
  # locale: each `localize` block generates that locale only, and is
  # dropped when it names other locales. A route outside `localize` would
  # be defined once per locale, so it raises.
  defp restrict_to_locale({:localize, meta, [[do: _] = block]}, locale_id) do
    {:localize, meta, [[locale_id], block]}
  end

  defp restrict_to_locale({:localize, meta, [locales, [do: _] = block]}, locale_id) do
    if locale_id in matched_locale_ids(locales) do
      {:localize, meta, [[locale_id], block]}
    end
  end

  defp restrict_to_locale({verb, _meta, [path | _args]}, _locale_id)
       when verb in @localizable_verbs do
    raise ArgumentError,
          "#{verb} #{Macro.to_string(path)} in localize_live_session/3 is not inside " <>
            "localize/1 or localize/2. Move it inside a localize block, or into a " <>
            "separate live_session/3."
  end

  defp restrict_to_locale({form, meta, args}, locale_id) when is_list(args) do
    {form, meta, Enum.map(args, &restrict_to_locale(&1, locale_id))}
  end

  defp restrict_to_locale({key, value}, locale_id) do
    {key, restrict_to_locale(value, locale_id)}
  end

  defp restrict_to_locale(list, locale_id) when is_list(list) do
    Enum.map(list, &restrict_to_locale(&1, locale_id))
  end

  defp restrict_to_locale(other, _locale_id) do
    other
  end

  defp matched_locale_ids(locales) do
    for locale <- List.wrap(locales),
        {:ok, %{matched_locale_id: locale_id}} <- [Localize.validate_locale(locale)] do
      locale_id
    end
  end

  @doc false
  def add_to_route(args, field, key, value) do
    case Enum.reverse(args) do
      [[do: block], last | rest] ->
        last
        |> put_route(field, key, value)
        |> combine(rest, do: block)
        |> Enum.reverse()

      [last | rest] ->
        last
        |> put_route(field, key, value)
        |> combine(rest)
        |> Enum.reverse()

      [] = last ->
        put_route(last, field, key, value)
    end
  end

  defp combine(first, rest) when is_list(first) and is_list(rest) do
    first ++ rest
  end

  defp combine(first, rest) do
    [first | rest]
  end

  defp combine(first, rest, block) when is_list(first) and is_list(rest) do
    [block | first ++ rest]
  end

  defp combine(first, rest, block) do
    [block, first | rest]
  end

  defp put_route([{first, _value} | _rest] = options, field, key, value) when is_atom(first) do
    {field_content, options} = Keyword.pop(options, field)
    options = [Keyword.put(options, field, put_value(field_content, key, value))]

    quote do
      unquote(options)
    end
  end

  defp put_route(last, field, key, value) do
    options =
      quote do
        [{unquote(field), %{unquote(key) => unquote(Macro.escape(value))}}]
      end

    [options, last]
  end

  defp put_value(nil, key, value) do
    quote do
      %{unquote(key) => unquote(Macro.escape(value))}
    end
  end

  defp put_value({:%{}, meta, key_values}, key, value) do
    {:%{}, meta, [{key, Macro.escape(value)} | key_values]}
  end

  # A map known only at runtime, such as `private: @route_private`.
  defp put_value(map, key, value) do
    quote do
      Map.put(unquote(map), unquote(key), unquote(Macro.escape(value)))
    end
  end

  defp canonical_route({verb, meta, [path, controller, action | _args]}) when is_atom(action) do
    {verb, meta, [path, controller, action]}
  end

  defp canonical_route({verb, meta, [path, controller | _args]}) do
    {verb, meta, [path, controller]}
  end

  defp canonical_route({:localize, _, [[do: {verb, meta, [path, controller, action]}]]})
       when is_atom(action) do
    {verb, meta, [path, controller, action]}
  end

  @doc false
  def routes(routes) do
    # Phoenix route structs become plain maps before they are changed.
    routes
    |> Enum.map(&Map.take(&1, [:private | @route_keys]))
    |> Enum.map(&strip_locale_from_helper/1)
    |> Enum.map(&add_locales_to_metadata/1)
    |> group_locales_by_path_helper_verb()
    |> Enum.map(&Map.take(&1, @route_keys))
  end

  defp group_locales_by_path_helper_verb([]) do
    []
  end

  defp group_locales_by_path_helper_verb([
         %{path: path, helper: helper, verb: verb} = first,
         %{path: path, helper: helper, verb: verb} = second | rest
       ]) do
    locales =
      [locale_from_args(second) | first.metadata.locales]
      |> Enum.uniq()
      |> Enum.sort()

    metadata = Map.put(first.metadata, :locales, locales)
    group_locales_by_path_helper_verb([%{first | metadata: metadata} | rest])
  end

  defp group_locales_by_path_helper_verb([first | rest]) do
    [first | group_locales_by_path_helper_verb(rest)]
  end

  defp add_locales_to_metadata(%{private: %{localize_locale: locale}} = route) do
    metadata = Map.put(route.metadata, :locales, [locale])
    %{route | metadata: metadata}
  end

  defp add_locales_to_metadata(other) do
    other
  end

  defp strip_locale_from_helper(%{private: %{localize_gettext_locale: _gettext_locale}} = route) do
    %{route | helper: Localize.Routes.LocalizedHelpers.base_helper(route)}
  end

  defp strip_locale_from_helper(%{private: %{}} = other) do
    other
  end

  defp strip_locale_from_helper(%{helper: nil} = route) do
    route
  end

  defp locale_from_args(%{private: %{localize_locale: locale}}) do
    locale
  end

  defp locale_from_args(_other) do
    nil
  end

  defp escape_interpolation(path) do
    Macro.prewalk(path, fn
      {{:., _, [Kernel, :to_string]}, _, [{:locale, _, _}]} ->
        ~S"#{locale}"

      {{:., _, [Kernel, :to_string]}, _, [{:language, _, _}]} ->
        ~S"#{language}"

      {{:., _, [Kernel, :to_string]}, _, [{:territory, _, _}]} ->
        ~S"#{territory}"

      other ->
        other
    end)
  end
end
