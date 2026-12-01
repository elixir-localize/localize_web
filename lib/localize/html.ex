defmodule Localize.HTML do
  @moduledoc """
  Facade module providing HTML form select helpers for localized data.

  This module delegates to specialized submodules that generate `<select>` tags and option lists for currencies, territories, territory subdivisions, locales, units of measure, and months. Each helper localizes display names according to the current or specified locale using the [Localize](https://hex.pm/packages/localize) library.

  ## Delegate Functions

  * `currency_select/3` and `currency_options/1` — see `Localize.HTML.Currency`.

  * `territory_select/3` and `territory_options/1` — see `Localize.HTML.Territory`.

  * `subdivision_select/3` and `subdivision_options/1` — see `Localize.HTML.Subdivision`.

  * `locale_select/3` and `locale_options/1` — see `Localize.HTML.Locale`.

  * `unit_select/3` and `unit_options/1` — see `Localize.HTML.Unit`.

  * `month_select/3` and `month_options/1` — see `Localize.HTML.Month`.

  * `message/1` — renders an MF2 message with inline markup, see `Localize.HTML.Message`.

  * The `lang` and `dir` of a page's `<html>` element, kept current across live navigation — see `Localize.HTML.Document`.

  * A language switcher, each language named in itself — see `Localize.HTML.LanguageSwitcher`.

  * `t/1`, `t/2` — compile-time MF2 translation macro for HEEx templates.
    Combines Gettext lookup with MF2 interpolation and markup rendering
    in one call: `{t("Hello, \#{@user.name}!")}`.

  """

  if Code.ensure_loaded?(Phoenix.Component) do
    @doc """
    Renders an MF2 message with its inline markup, as
    `Localize.HTML.Message.message/1` does.

    ### Arguments

    * `assigns` is the component's assigns: `:msgid`, and optionally
      `:bindings`, `:locale` and `:components`, as for
      `Localize.HTML.Message.message/1`.

    ### Returns

    * The rendered message, a `t:Phoenix.LiveView.Rendered.t/0`.

    ### Examples

        <Localize.HTML.message msgid="Visit {#link href=|/home|}home{/link}" />

    """
    defdelegate message(assigns), to: Localize.HTML.Message
  end

  @doc """
  Translates an MF2 message at compile time and renders it (including
  inline markup) at runtime.

  This is the macro-form equivalent of `~t` + `<.message>` combined.
  Suitable for use directly inside HEEx body interpolation:

      <h1>{t("Hello, \#{@user.name}!")}</h1>
      <p>{t("By signing up you accept our {#link navigate=|/terms|}terms{/link}.")}</p>

  Elixir-style `\#{expr}` interpolations are rewritten as MF2 `{$name}`
  placeholders at compile time using the same key-derivation rules as
  the `~t` sigil (see `Localize.Message.Sigils`). The canonical msgid
  is registered with Gettext for translation extraction; at runtime the
  translated message is walked via
  `Localize.Message.format_to_safe_list/3` so MF2 markup tags such as
  `{#bold}…{/bold}` and `{#link href=…}…{/link}` are dispatched to the
  Phoenix function components registered with `Localize.HTML.Message`.

  The calling module must opt in with:

      use Localize.Message.Sigils, backend: MyApp.Gettext

  ### Arguments

  * `msgid` is an MF2 message string literal. May contain Elixir
    `\#{expr}` interpolations.

  * `options` is a keyword list of options. The default is `[]`.

  ### Options

  * `:locale` overrides the current locale for this render only.
    The default is `Localize.get_locale/0`.

  * `:components` is a map of `%{markup_name => renderer_fun}` that
    overrides the default markup component registry for this render
    only. The default is `%{}`.

  ### Returns

  * A `Phoenix.HTML.safe()` value suitable for HEEx interpolation. A translation that cannot be rendered, such as one with invalid MF2 syntax, logs a warning and renders its source text, escaped, rather than raising.

  ### Examples

      {t("Hello, world!")}
      {t("Hello, \#{name}!")}
      {t("Read {#bold}\#{count} item(s){/bold}")}
      {t("Click {#link patch=|/x|}here{/link}", locale: :fr)}

  """
  defmacro t(msgid, options \\ []) do
    build_t_ast(msgid, options, __CALLER__)
  end

  defp build_t_ast(msgid_ast, options_ast, caller) do
    config = Localize.Message.Sigils.fetch_config!(caller, [])
    meta = []

    pieces =
      case msgid_ast do
        binary when is_binary(binary) ->
          [binary]

        {:<<>>, _meta, pieces} ->
          pieces

        other ->
          raise CompileError,
            file: caller.file,
            line: caller.line,
            description:
              "Localize.HTML.t/1 requires a string literal msgid, got: #{Macro.to_string(other)}"
      end

    {msgid, bindings} = Localize.Message.Sigils.extract_interpolations!(pieces, caller, meta)

    canonical =
      Localize.Message.Sigils.compile_time_parse_or_raise!(
        msgid,
        [pretty: false],
        caller,
        meta,
        "Localize.HTML.t/1"
      )

    %{backend: backend, domain: domain, context: context} = config
    bindings_map_ast = {:%{}, [], bindings}

    quote do
      translated =
        Gettext.Macros.dpgettext_with_backend(
          unquote(backend),
          unquote(domain),
          unquote(context),
          unquote(canonical),
          Localize.Gettext.Interpolation.skip_interpolation_sentinel()
        )

      Localize.HTML.Message.render_to_safe_or_source(
        translated,
        unquote(bindings_map_ast),
        unquote(options_ast)
      )
    end
  end

  @doc """
  Generates a `<select>` tag of currencies, as `Localize.HTML.Currency.select/3` does.

  ### Arguments

  * `form` is a `t:Phoenix.HTML.Form.t/0` form, or an atom naming the form.

  * `field` is a `t:Phoenix.HTML.Form.field/0` field.

  * `options` is a keyword list of options.

  ### Options

  * The options of `Localize.HTML.Currency.select/3`.

  ### Returns

  * A `t:Phoenix.HTML.safe/0` select tag, or

  * `{:error, exception}` when an option is invalid.

  ### Examples

      iex> Localize.HTML.currency_select(:my_form, :currency, currencies: [:USD, :EUR], selected: :USD, locale: :en)
      ...> |> Phoenix.HTML.safe_to_string()
      ~s(<select id="my_form_currency" name="my_form[currency]"><option value="EUR">EUR - Euro</option><option selected value="USD">USD - US Dollar</option></select>)

  """
  defdelegate currency_select(form, field, options), to: Localize.HTML.Currency, as: :select

  @doc """
  Returns the options of a `<select>` tag of currencies, as `Localize.HTML.Currency.currency_options/1` does.

  ### Arguments

  * `options` is a keyword list of options.

  ### Options

  * The options of `Localize.HTML.Currency.currency_options/1`.

  ### Returns

  * A list of `{display_name, currency_code}` tuples, or

  * `{:error, exception}` when an option is invalid.

  ### Examples

      iex> Localize.HTML.currency_options(currencies: [:USD, :EUR], locale: :en)
      [{"EUR - Euro", "EUR"}, {"USD - US Dollar", "USD"}]

  """
  defdelegate currency_options(options), to: Localize.HTML.Currency, as: :currency_options

  @doc """
  Generates a `<select>` tag of units of measure, as `Localize.HTML.Unit.select/3` does.

  ### Arguments

  * `form` is a `t:Phoenix.HTML.Form.t/0` form, or an atom naming the form.

  * `field` is a `t:Phoenix.HTML.Form.field/0` field.

  * `options` is a keyword list of options.

  ### Options

  * The options of `Localize.HTML.Unit.select/3`.

  ### Returns

  * A `t:Phoenix.HTML.safe/0` select tag, or

  * `{:error, exception}` when an option is invalid.

  ### Examples

      iex> Localize.HTML.unit_select(:my_form, :unit, units: [:foot, :meter], selected: :foot, locale: :en)
      ...> |> Phoenix.HTML.safe_to_string()
      ~s(<select id="my_form_unit" name="my_form[unit]"><option selected value="foot">feet</option><option value="meter">meters</option></select>)

  """
  defdelegate unit_select(form, field, options), to: Localize.HTML.Unit, as: :select

  @doc """
  Returns the options of a `<select>` tag of units of measure, as `Localize.HTML.Unit.unit_options/1` does.

  ### Arguments

  * `options` is a keyword list of options.

  ### Options

  * The options of `Localize.HTML.Unit.unit_options/1`.

  ### Returns

  * A list of `{display_name, unit}` tuples, or

  * `{:error, exception}` when an option is invalid.

  ### Examples

      iex> Localize.HTML.unit_options(units: [:foot, :meter], locale: :en)
      [{"feet", "foot"}, {"meters", "meter"}]

  """
  defdelegate unit_options(options), to: Localize.HTML.Unit, as: :unit_options

  @doc """
  Generates a `<select>` tag of territories, as `Localize.HTML.Territory.select/3` does.

  ### Arguments

  * `form` is a `t:Phoenix.HTML.Form.t/0` form, or an atom naming the form.

  * `field` is a `t:Phoenix.HTML.Form.field/0` field.

  * `options` is a keyword list of options.

  ### Options

  * The options of `Localize.HTML.Territory.select/3`.

  ### Returns

  * A `t:Phoenix.HTML.safe/0` select tag, or

  * `{:error, exception}` when an option is invalid.

  ### Examples

      iex> Localize.HTML.territory_select(:my_form, :territory, territories: [:AU, :NZ], selected: :AU, locale: :en)
      ...> |> Phoenix.HTML.safe_to_string()
      ~s(<select id="my_form_territory" name="my_form[territory]"><option selected value="AU">🇦🇺 Australia</option><option value="NZ">🇳🇿 New Zealand</option></select>)

  """
  defdelegate territory_select(form, field, options), to: Localize.HTML.Territory, as: :select

  @doc """
  Returns the options of a `<select>` tag of territories, as `Localize.HTML.Territory.territory_options/1` does.

  ### Arguments

  * `options` is a keyword list of options.

  ### Options

  * The options of `Localize.HTML.Territory.territory_options/1`.

  ### Returns

  * A list of `{display_name, territory_code}` tuples, or

  * `{:error, exception}` when an option is invalid.

  ### Examples

      iex> Localize.HTML.territory_options(territories: [:AU, :NZ], locale: :en)
      [{"🇦🇺 Australia", :AU}, {"🇳🇿 New Zealand", :NZ}]

  """
  defdelegate territory_options(options), to: Localize.HTML.Territory, as: :territory_options

  @doc """
  Generates a `<select>` tag of the subdivisions of a territory, as `Localize.HTML.Subdivision.select/3` does.

  ### Arguments

  * `form` is a `t:Phoenix.HTML.Form.t/0` form, or an atom naming the form.

  * `field` is a `t:Phoenix.HTML.Form.field/0` field.

  * `options` is a keyword list of options.

  ### Options

  * The options of `Localize.HTML.Subdivision.select/3`.

  ### Returns

  * A `t:Phoenix.HTML.safe/0` select tag, or

  * `{:error, exception}` when an option is invalid.

  ### Examples

      iex> html = Localize.HTML.subdivision_select(:my_form, :state, territory: :au, selected: "act", locale: :en)
      iex> Phoenix.HTML.safe_to_string(html) =~ ~s(<option selected value="act">Australian Capital Territory</option>)
      true

  """
  defdelegate subdivision_select(form, field, options), to: Localize.HTML.Subdivision, as: :select

  @doc """
  Returns the options of a `<select>` tag of the subdivisions of a territory, as `Localize.HTML.Subdivision.subdivision_options/1` does.

  ### Arguments

  * `options` is a keyword list of options.

  ### Options

  * The options of `Localize.HTML.Subdivision.subdivision_options/1`.

  ### Returns

  * A list of `{display_name, subdivision_code}` tuples, or

  * `{:error, exception}` when an option is invalid.

  ### Examples

      iex> options = Localize.HTML.subdivision_options(territory: :au, locale: :en)
      iex> Enum.take(options, 2)
      [{"Australian Capital Territory", "act"}, {"New South Wales", "nsw"}]

  """
  defdelegate subdivision_options(options),
    to: Localize.HTML.Subdivision,
    as: :subdivision_options

  @doc """
  Generates a `<select>` tag of locales, as `Localize.HTML.Locale.select/3` does.

  ### Arguments

  * `form` is a `t:Phoenix.HTML.Form.t/0` form, or an atom naming the form.

  * `field` is a `t:Phoenix.HTML.Form.field/0` field.

  * `options` is a keyword list of options.

  ### Options

  * The options of `Localize.HTML.Locale.select/3`.

  ### Returns

  * A `t:Phoenix.HTML.safe/0` select tag, or

  * `{:error, exception}` when an option is invalid.

  ### Examples

      iex> Localize.HTML.locale_select(:my_form, :locale_list, locales: ["en", "fr"], selected: "en", locale: :en)
      ...> |> Phoenix.HTML.safe_to_string()
      ~s(<select id="my_form_locale_list" lang="en" name="my_form[locale_list]"><option selected value="en">English</option><option value="fr">French</option></select>)

  """
  defdelegate locale_select(form, field, options), to: Localize.HTML.Locale, as: :select

  @doc """
  Returns the options of a `<select>` tag of locales, as `Localize.HTML.Locale.locale_options/1` does.

  ### Arguments

  * `options` is a keyword list of options.

  ### Options

  * The options of `Localize.HTML.Locale.locale_options/1`.

  ### Returns

  * A list of `{display_name, locale}` tuples, or

  * `{:error, exception}` when an option is invalid.

  ### Examples

      iex> Localize.HTML.locale_options(locales: ["en", "fr"], locale: :en)
      [{"English", "en"}, {"French", "fr"}]

  """
  defdelegate locale_options(options), to: Localize.HTML.Locale, as: :locale_options

  @doc """
  Generates a `<select>` tag of months, as `Localize.HTML.Month.select/3` does.

  ### Arguments

  * `form` is a `t:Phoenix.HTML.Form.t/0` form, or an atom naming the form.

  * `field` is a `t:Phoenix.HTML.Form.field/0` field.

  * `options` is a keyword list of options.

  ### Options

  * The options of `Localize.HTML.Month.select/3`.

  ### Returns

  * A `t:Phoenix.HTML.safe/0` select tag, or

  * `{:error, exception}` when an option is invalid.

  ### Examples

      iex> Localize.HTML.month_select(:my_form, :month, months: [1, 2], selected: 1, locale: :en)
      ...> |> Phoenix.HTML.safe_to_string()
      ~s(<select id="my_form_month" name="my_form[month]"><option selected value="1">January</option><option value="2">February</option></select>)

  """
  defdelegate month_select(form, field, options), to: Localize.HTML.Month, as: :select

  @doc """
  Returns the options of a `<select>` tag of months, as `Localize.HTML.Month.month_options/1` does.

  ### Arguments

  * `options` is a keyword list of options.

  ### Options

  * The options of `Localize.HTML.Month.month_options/1`.

  ### Returns

  * A list of `{month_name, month_number}` tuples, or

  * `{:error, exception}` when an option is invalid.

  ### Examples

      iex> Localize.HTML.month_options(months: [1, 2], locale: :en)
      [{"January", 1}, {"February", 2}]

  """
  defdelegate month_options(options), to: Localize.HTML.Month, as: :month_options
end
