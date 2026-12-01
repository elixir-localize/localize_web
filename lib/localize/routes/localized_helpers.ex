defmodule Localize.Routes.LocalizedHelpers do
  @moduledoc """
  Generates a module that implements localized route helpers.

  At compile time, this module introspects the Phoenix-generated helpers module and creates wrapper functions that dispatch to the correct locale-specific helper based on the current locale. It also generates `*_links` functions that produce a map of locale-to-URL pairs suitable for `hreflang` link tags.

  """

  @type locale_name :: String.t()
  @type url :: String.t()

  @known_suffixes ["path", "url"]

  @doc """
  Defines the `LocalizedHelpers` module of a router from its routes.

  `use Localize.Routes` calls it before the router compiles; an application
  does not call it.

  ### Arguments

  * `env` is the router's `t:Macro.Env.t/0`.

  * `routes` is the router's routes, each with its expressions.

  * `options` is a keyword list of options.

  ### Options

  * `:docs` is the moduledoc of the generated module, or `false` for none.
    The default is `true`.

  ### Returns

  * The result of defining the module, as `Module.create/3` returns it.

  """
  def define(env, routes, options \\ []) do
    localized_helper_module = Module.concat([env.module, LocalizedHelpers])
    helper_module = Module.concat([env.module, Helpers])
    gettext_backend = Module.get_attribute(env.module, :_gettext_backend)

    routes =
      Enum.reject(routes, fn {route, _exprs} ->
        is_nil(route.helper) or route.kind == :forward
      end)

    groups = Enum.group_by(routes, fn {route, _exprs} -> route.helper end)

    docs = Keyword.get(options, :docs, true)
    route_locales = Localize.Routes.locales_from_gettext(gettext_backend)
    localized_helpers = localized_helpers(groups, route_locales)
    non_localized_helpers = non_localized_helpers(groups, helper_module)
    delegate_helpers = delegate_helpers(groups, helper_module, gettext_backend)
    other_delegates = other_delegates(helper_module)
    catch_all = catch_all(groups, helper_module)

    code =
      quote do
        @moduledoc unquote(docs) &&
                     """
                     Module with localized helpers generated from #{inspect(unquote(env.module))}.
                     """

        alias Localize.Routes.LocalizedHelpers

        unquote_splicing(localized_helpers)
        unquote_splicing(non_localized_helpers)
        unquote_splicing(delegate_helpers)
        unquote(other_delegates)
        unquote_splicing(catch_all)
        unquote_splicing(href_link_helpers(routes))
      end

    Module.create(localized_helper_module, code, line: env.line, file: env.file)
  end

  # The localized helpers: for each helper, one clause per action, which
  # matches the action and dispatches over the locales that action has a
  # route in, then a generic clause per arity for any other action, which
  # keeps every locale so the helper it delegates to reports the action.
  # Two routes may share a helper but not their locales, and a clause that
  # took any action would read `page_path(conn, :show, 1)` as an action with
  # params `1` in a locale that has no route of that shape. Sorted so the
  # clauses of a name and arity stay together, the action clauses first.
  defp localized_helpers(groups, route_locales) do
    helper_locales = helper_locales(groups, route_locales)
    escaped_locales = Macro.escape(route_locales)

    action_clauses =
      groups
      |> localized_action_entries()
      |> Enum.flat_map(&action_clauses(&1, helper_locales))

    generic_clauses =
      groups
      |> localized_entries()
      |> Enum.flat_map(&generic_clauses(&1, escaped_locales))

    (action_clauses ++ generic_clauses)
    |> Enum.sort_by(fn {function, arity, priority, _clause} -> {function, arity, priority} end)
    |> Enum.map(fn {_function, _arity, _priority, clause} -> clause end)
  end

  defp localized_action_entries(groups) do
    entries =
      for {_helper, helper_routes} <- groups,
          {route, exprs} <- helper_routes,
          localized_route?(route),
          suffix <- @known_suffixes do
        {_bins, vars} = :lists.unzip(exprs.binding)
        {base_helper(route), suffix, route.plug_opts, vars}
      end

    Enum.uniq_by(entries, fn {name, suffix, action, vars} ->
      {name, suffix, action, length(vars)}
    end)
  end

  defp localized_entries(groups) do
    entries =
      for {_helper, helper_routes} <- groups,
          {_, [{route, exprs} | _]} <- routes_in_order(helper_routes),
          suffix <- @known_suffixes,
          localized_route?(route) do
        {_bins, vars} = :lists.unzip(exprs.binding)
        {base_helper(route), suffix, vars}
      end

    Enum.uniq_by(entries, fn {name, suffix, vars} -> {name, suffix, length(vars)} end)
  end

  # The tags of the action's routes are baked into its clauses and handed
  # to `Localize.Routes.route_locale/2` as they are: a locale the action has
  # no route in gets the default locale's route rather than no clause.
  defp action_clauses({name, suffix, action, vars}, helper_locales) do
    locales =
      helper_locales
      |> Map.fetch!({name, length(vars)})
      |> Map.fetch!(action)

    function = :"#{name}_#{suffix}"
    arity = length(vars) + 2
    escaped_action = Macro.escape(action)
    escaped_locales = Macro.escape(locales)

    without_params =
      quote generated: true do
        def unquote(function)(
              conn_or_endpoint,
              unquote(escaped_action),
              unquote_splicing(vars)
            ) do
          locale = Localize.Routes.route_locale(Localize.get_locale(), unquote(escaped_locales))

          helper(
            unquote(name),
            unquote(suffix),
            locale,
            conn_or_endpoint,
            unquote(escaped_action),
            unquote_splicing(vars),
            %{}
          )
        end
      end

    with_params =
      quote generated: true do
        def unquote(function)(
              conn_or_endpoint,
              unquote(escaped_action),
              unquote_splicing(vars),
              params
            ) do
          locale = Localize.Routes.route_locale(Localize.get_locale(), unquote(escaped_locales))

          helper(
            unquote(name),
            unquote(suffix),
            locale,
            conn_or_endpoint,
            unquote(escaped_action),
            unquote_splicing(vars),
            params
          )
        end
      end

    [{function, arity, 0, without_params}, {function, arity + 1, 1, with_params}]
  end

  defp generic_clauses({name, suffix, vars}, escaped_locales) do
    function = :"#{name}_#{suffix}"
    arity = length(vars) + 2

    without_params =
      quote generated: true do
        def unquote(function)(
              conn_or_endpoint,
              plug_opts,
              unquote_splicing(vars)
            ) do
          locale = Localize.Routes.route_locale(Localize.get_locale(), unquote(escaped_locales))

          helper(
            unquote(name),
            unquote(suffix),
            locale,
            conn_or_endpoint,
            plug_opts,
            unquote_splicing(vars),
            %{}
          )
        end
      end

    with_params =
      quote generated: true do
        def unquote(function)(
              conn_or_endpoint,
              plug_opts,
              unquote_splicing(vars),
              params
            ) do
          locale = Localize.Routes.route_locale(Localize.get_locale(), unquote(escaped_locales))

          helper(
            unquote(name),
            unquote(suffix),
            locale,
            conn_or_endpoint,
            plug_opts,
            unquote_splicing(vars),
            params
          )
        end
      end

    [{function, arity, 2, without_params}, {function, arity + 1, 3, with_params}]
  end

  defp non_localized_helpers(groups, helper_module) do
    for {_helper, helper_routes} <- groups,
        {_, [{route, exprs} | _]} <- routes_in_order(helper_routes),
        suffix <- @known_suffixes,
        !localized_route?(route) do
      {_bins, vars} = :lists.unzip(exprs.binding)

      quote generated: true do
        def unquote(:"#{route.helper}_#{suffix}")(
              conn_or_endpoint,
              plug_opts,
              unquote_splicing(vars)
            ) do
          unquote(helper_module).unquote(:"#{route.helper}_#{suffix}")(
            conn_or_endpoint,
            plug_opts,
            unquote_splicing(vars)
          )
        end

        def unquote(:"#{route.helper}_#{suffix}")(
              conn_or_endpoint,
              plug_opts,
              unquote_splicing(vars),
              params
            ) do
          unquote(helper_module).unquote(:"#{route.helper}_#{suffix}")(
            conn_or_endpoint,
            plug_opts,
            unquote_splicing(vars),
            params
          )
        end
      end
    end
  end

  # For each localized helper, keyed by its name and its number of path
  # parameters, the Gettext locales each action has a route in, in the order
  # of `route_locales`. A route inside `localize [:en, :fr]` is in those two
  # locales only, and two routes may share a helper but not their locales:
  # `get "/pages/:page"` in every locale and `resources "/comments"` in two
  # are both `page_path/3`.
  defp helper_locales(groups, route_locales) do
    groups
    |> Enum.flat_map(fn {_helper, helper_routes} -> helper_routes end)
    |> Enum.filter(fn {route, _exprs} -> localized_route?(route) end)
    |> Enum.group_by(&helper_key/1, fn {route, _exprs} -> route end)
    |> Map.new(fn {key, routes} -> {key, action_locales(routes, route_locales)} end)
  end

  defp helper_key({route, exprs}) do
    {base_helper(route), length(exprs.binding)}
  end

  defp action_locales(routes, route_locales) do
    routes
    |> Enum.group_by(& &1.plug_opts, & &1.private.localize_locale.matched_locale_id)
    |> Map.new(fn {action, locale_ids} ->
      {action, Enum.filter(route_locales, &(&1.matched_locale_id in locale_ids))}
    end)
  end

  defp localized_route?(route) do
    Map.has_key?(route.private, :localize_locale)
  end

  defp delegate_helpers(groups, helper_module, gettext_backend) do
    route_locales = Localize.Routes.locales_from_gettext(gettext_backend)

    for {_helper, helper_routes} <- groups,
        {_, [{route, exprs} | _]} <- routes_in_order(helper_routes),
        locale <- route_locales,
        {:ok, gettext_locale} = Localize.Locale.gettext_locale_id(locale, gettext_backend),
        suffix <- @known_suffixes,
        helper_fun_name = strip_locale(route.helper, gettext_locale),
        helper_fun_name != route.helper do
      {_bins, vars} = :lists.unzip(exprs.binding)

      quote generated: true do
        @doc false
        def helper(
              unquote(helper_fun_name),
              unquote(suffix),
              %Localize.LanguageTag{matched_locale_id: unquote(locale.matched_locale_id)},
              conn_or_endpoint,
              plug_opts,
              unquote_splicing(vars),
              params
            ) do
          unquote(helper_module).unquote(:"#{route.helper}_#{suffix}")(
            conn_or_endpoint,
            plug_opts,
            unquote_splicing(vars),
            params
          )
        end
      end
    end
  end

  defp catch_all(groups, helper_module) do
    for {helper, [{first_route, _first_exprs} | _] = routes_and_exprs} <- groups,
        proxy_helper = base_helper(first_route),
        helper != proxy_helper do
      routes =
        routes_and_exprs
        |> Enum.map(fn {routes, exprs} ->
          {routes.plug_opts, Enum.map(exprs.binding, &elem(&1, 0))}
        end)
        |> Enum.sort()

      params_lengths =
        routes
        |> Enum.map(fn {_, bindings} -> length(bindings) end)
        |> Enum.uniq()

      binding_lengths = Enum.reject(params_lengths, &((&1 - 1) in params_lengths))

      catch_all_no_params =
        for length <- binding_lengths do
          binding = List.duplicate({:_, [], nil}, length)
          arity = length + 2

          quote generated: true do
            def helper(
                  unquote(proxy_helper),
                  suffix,
                  locale,
                  conn_or_endpoint,
                  action,
                  unquote_splicing(binding)
                ) do
              path(conn_or_endpoint, "/")

              raise_route_error(
                unquote(proxy_helper),
                suffix,
                unquote(arity),
                action,
                locale,
                unquote(helper_module),
                unquote(helper),
                []
              )
            end
          end
        end

      catch_all_params =
        for length <- params_lengths do
          binding = List.duplicate({:_, [], nil}, length)
          arity = length + 2

          quote generated: true do
            def helper(
                  unquote(proxy_helper),
                  suffix,
                  locale,
                  conn_or_endpoint,
                  action,
                  unquote_splicing(binding),
                  params
                ) do
              path(conn_or_endpoint, "/")

              raise_route_error(
                unquote(proxy_helper),
                suffix,
                unquote(arity + 1),
                action,
                locale,
                unquote(helper_module),
                unquote(helper),
                params
              )
            end

            defp raise_route_error(
                   unquote(proxy_helper),
                   suffix,
                   arity,
                   action,
                   locale,
                   unquote(helper_module),
                   unquote(helper),
                   params
                 ) do
              Localize.Routes.LocalizedHelpers.raise_route_error(
                __MODULE__,
                "#{unquote(proxy_helper)}_#{suffix}",
                arity,
                action,
                locale,
                unquote(helper_module),
                unquote(helper),
                unquote(Macro.escape(routes)),
                params
              )
            end
          end
        end

      quote do
        unquote_splicing(catch_all_no_params)
        unquote_splicing(catch_all_params)
      end
    end
  end

  defp other_delegates(helper_module) do
    quote do
      @doc """
      Generates the path information including any necessary prefix.
      """
      def path(data, path) do
        unquote(helper_module).path(data, path)
      end

      @doc """
      Generates the connection/endpoint base URL without any path information.
      """
      def url(data) do
        unquote(helper_module).url(data)
      end

      @doc """
      Generates path to a static asset given its file path.
      """
      def static_path(conn_or_endpoint, path) do
        unquote(helper_module).static_path(conn_or_endpoint, path)
      end

      @doc """
      Generates url to a static asset given its file path.
      """
      def static_url(conn_or_endpoint, path) do
        unquote(helper_module).static_url(conn_or_endpoint, path)
      end

      @doc """
      Generates an integrity hash to a static asset given its file path.
      """
      def static_integrity(conn_or_endpoint, path) do
        unquote(helper_module).static_integrity(conn_or_endpoint, path)
      end

      @doc """
      Generates HTML `link` tags for a given map of locale => URLs.

      This function generates `<link .../>` tags that should be placed
      in the `<head>` section of an HTML document to indicate the
      different language versions of a given page.

      ### Arguments

      * `url_map` is a map of locale to fully-qualified URL, as returned by
        the generated `*_links` helpers.

      ### Returns

      * `{:ok, safe}` where `safe` is rendered HTML, or

      * `{:error, exception}` for a locale that does not resolve or a URL
        that is not fully qualified.

      """
      @spec hreflang_links(%{LocalizedHelpers.locale_name() => LocalizedHelpers.url()}) ::
              {:ok, Phoenix.HTML.safe()} | {:error, Exception.t()}

      def hreflang_links(url_map) do
        Localize.Routes.LocalizedHelpers.hreflang_links(url_map)
      end
    end
  end

  defp href_link_helpers(routes) do
    for {helper, routes_by_locale} <- helper_by_locale(routes),
        {vars, locales} <- routes_by_locale do
      if locales == [] do
        quiet_vars =
          Enum.map(vars, fn var ->
            quote do
              _ = unquote(var)
            end
          end)

        quote generated: true, location: :keep do
          def unquote(:"#{helper}_links")(conn_or_endpoint, plug_opts, unquote_splicing(vars)) do
            unquote_splicing(quiet_vars)
            Map.new()
          end
        end
      else
        quote generated: true, location: :keep do
          def unquote(:"#{helper}_links")(conn_or_endpoint, plug_opts, unquote_splicing(vars)) do
            for locale <- unquote(Macro.escape(locales)) do
              Localize.with_locale(locale, fn ->
                {
                  to_string(locale.matched_locale_id),
                  unquote(:"#{helper}_url")(conn_or_endpoint, plug_opts, unquote_splicing(vars))
                }
              end)
            end
            |> Map.new()
          end
        end
      end
    end
  end

  defp routes_in_order(routes) do
    routes
    |> Enum.group_by(fn {_route, exprs} -> length(exprs.binding) end)
    |> Enum.sort()
  end

  @doc false
  def helper_by_locale(routes) do
    routes
    |> Enum.group_by(fn {route, _exprs} ->
      if localized_route?(route), do: base_helper(route), else: route.helper
    end)
    |> Enum.map(fn {helper, routes} ->
      {helper, routes_by_locale(routes)}
    end)
  end

  defp routes_by_locale(routes) do
    Enum.group_by(
      routes,
      fn {_route, exprs} -> elem(:lists.unzip(exprs.binding), 1) end,
      fn {route, _exprs} -> route.private[:localize_locale] end
    )
    |> Enum.map(fn
      {vars, [nil]} -> {vars, []}
      {vars, locales} -> {vars, Enum.uniq(locales)}
    end)
  end

  @doc false
  @dialyzer {:nowarn_function, raise_route_error: 9}
  def raise_route_error(mod, fun, arity, action, locale, helper_module, helper, routes, params) do
    cond do
      localized_fun_exists?(helper_module, helper, fun, arity) ->
        "no function clause for #{inspect(mod)}.#{fun}/#{arity} for locale #{inspect(locale)}"
        |> invalid_route_error(fun, routes)

      is_atom(action) and not Keyword.has_key?(routes, action) ->
        "no action #{inspect(action)} for #{inspect(mod)}.#{fun}/#{arity}"
        |> invalid_route_error(fun, routes)

      is_list(params) or is_map(params) ->
        "no function clause for #{inspect(mod)}.#{fun}/#{arity} and action #{inspect(action)}"
        |> invalid_route_error(fun, routes)

      true ->
        invalid_param_error(mod, fun, arity, action, routes)
    end
  end

  defp localized_fun_exists?(helper_module, helper, fun, arity) do
    suffix = String.split(fun, "_") |> Enum.reverse() |> hd()
    helper = :"#{helper}_#{suffix}"
    function_exported?(helper_module, helper, arity)
  end

  @spec invalid_route_error(String.t(), atom(), keyword()) :: no_return()
  defp invalid_route_error(prelude, fun, routes) do
    suggestions =
      for {action, bindings} <- routes do
        bindings = Enum.join([inspect(action) | bindings], ", ")
        "\n    #{fun}(conn_or_endpoint, #{bindings}, params \\\\ [])"
      end

    raise ArgumentError,
          "#{prelude}. The following actions/clauses are supported:\n#{suggestions}"
  end

  @spec invalid_param_error(module(), atom(), non_neg_integer(), term(), keyword()) :: no_return()
  defp invalid_param_error(mod, fun, arity, action, routes) do
    call_vars = Keyword.fetch!(routes, action)

    raise ArgumentError, """
    #{inspect(mod)}.#{fun}/#{arity} called with invalid params.
    The last argument to this function should be a keyword list or a map.
    For example:

        #{fun}(#{Enum.join(["conn", ":#{action}" | call_vars], ", ")}, page: 5, per_page: 10)

    It is possible you have called this function without defining the proper
    number of path segments in your router.
    """
  end

  @doc """
  Generates `rel="alternate"` `hreflang` link tags for a map of locale to URL.

  Every locale is validated and rendered in canonical BCP 47 form, and every
  URL must be fully qualified. A malformed annotation is ignored silently by
  search engines and agents — the site simply appears not to declare the
  variant — so an error is returned rather than bad markup emitted.

  ### Arguments

  * `url_map` is a map of locale to fully-qualified URL, as returned by the
    generated `*_links` helpers. The key `"x-default"` designates the
    fallback variant and is emitted as-is.

  * `options` is a keyword list of options.

  ### Options

  * `:canonicalize` and `:invalid` are as for `Localize.HTML.Hreflang.links/2`.

  ### Returns

  * `{:ok, safe}` where `safe` is rendered HTML, or

  * `{:error, exception}` when a URL is not fully qualified, a locale is not
    recognised, or an option is not valid.

  Anything other than a map, such as `nil`, generates no links.

  ### Examples

      iex> {:ok, links} =
      ...>   Localize.Routes.LocalizedHelpers.hreflang_links(%{
      ...>     "en" => "https://example.com/",
      ...>     "fr" => "https://example.com/fr/"
      ...>   })
      iex> Phoenix.HTML.safe_to_string(links)
      ~s(<link href="https://example.com/" hreflang="en" rel="alternate">\\n<link href="https://example.com/fr/" hreflang="fr" rel="alternate">)

  """
  @spec hreflang_links(%{locale_name() => url()} | term(), keyword()) ::
          {:ok, Phoenix.HTML.safe()} | {:error, Exception.t()}
  def hreflang_links(url_map, options \\ [])

  def hreflang_links(url_map, options) when is_map(url_map) or is_nil(url_map),
    do: Localize.HTML.Hreflang.links(url_map, options)

  def hreflang_links(_url_map, _options), do: {:ok, {:safe, []}}

  # `Localize.Routes` names a localized route's helper with its Gettext locale
  # as a suffix on each of the helper's names (`user_fr_face_fr`, nested), so
  # that every locale's route has a helper of its own. The helpers are
  # generated under the name without those suffixes, which are removed by the
  # Gettext locale the route records, never by reading a locale from the name.
  @doc false
  def base_helper(%{helper: helper, private: %{localize_gettext_locale: gettext_locale}})
      when is_binary(helper) do
    strip_locale(helper, gettext_locale)
  end

  def base_helper(%{helper: helper}) do
    helper
  end

  @doc false
  def strip_locale(nil, _gettext_locale) do
    nil
  end

  def strip_locale(helper, gettext_locale) when is_binary(gettext_locale) do
    suffix = "_" <> gettext_locale

    helper
    |> String.split(suffix <> "_")
    |> Enum.join("_")
    |> String.replace_suffix(suffix, "")
  end
end
