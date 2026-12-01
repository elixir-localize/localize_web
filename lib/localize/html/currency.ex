defmodule Localize.HTML.Currency do
  @moduledoc """
  Generates HTML `<select>` tags and option lists for localized currency display.

  Currencies are displayed with their currency code and localized name. The list of currencies, sort order, and display format are all configurable.

  """

  @type select_options :: [
          {:currencies, [atom() | binary(), ...]}
          | {:locale, Localize.locale() | Localize.LanguageTag.t()}
          | {:collator, function()}
          | {:mapper, (Localize.Currency.t() -> String.t())}
          | {:selected, atom() | binary()}
          | {:prompt, String.t()}
        ]

  alias Localize.HTML.Options

  @omit_from_select_options [:currencies, :locale, :mapper, :collator]

  @doc """
  Generates an HTML select tag for a currency list that can be used with a `Phoenix.HTML.Form.t`.

  ### Arguments

  * `form` is a `t:Phoenix.HTML.Form.t/0` form, or an atom naming the form.

  * `field` is a `t:Phoenix.HTML.Form.field/0` field.

  * `options` is a `t:Keyword.t/0` list of options.

  ### Options

  * `:currencies` defines the list of currencies to be displayed in the select tag. The default is `Localize.Currency.known_currency_codes/0`.

  * `:locale` defines the locale to be used to localise the description of the currencies. The default is the locale returned by `Localize.get_locale/0`.

  * `:collator` is a function used to sort the currencies in the selection list. The default sorts by name in the CLDR collation of the display locale, `:locale`.

  * `:mapper` is a function that creates the text to be displayed in the select tag for each currency. The default function is `&({&1.code <> " - " <> &1.name, &1.code})`.

  * `:selected` identifies the currency that is to be selected by default in the select tag. The default is `nil`.

  * `:prompt` is a prompt displayed at the top of the select box.

  * Any other option is an attribute of the `<select>` tag, such as `:class` or `:data`. A value that cannot be an HTML attribute returns an error.

  ### Returns

  * A `t:Phoenix.HTML.safe/0` select tag, or

  * `{:error, exception}` when an option is invalid.

  ### Examples

      iex> Localize.HTML.Currency.select(:my_form, :currency, currencies: [:USD, :EUR], selected: :USD, locale: :en)
      ...> |> Phoenix.HTML.safe_to_string()
      ~s(<select id="my_form_currency" name="my_form[currency]"><option value="EUR">EUR - Euro</option><option selected value="USD">USD - US Dollar</option></select>)

  """
  @spec select(
          form :: Phoenix.HTML.Form.t() | atom(),
          field :: Phoenix.HTML.Form.field(),
          select_options
        ) ::
          Phoenix.HTML.safe()
          | {:error, Exception.t()}

  def select(form, field, options \\ []) do
    case validate_options(options) do
      {:ok, options} ->
        select_options =
          options
          |> Map.drop(@omit_from_select_options)
          |> Map.to_list()

        Options.select(
          form,
          field,
          build_currency_options(options),
          select_options
        )

      {:error, exception} ->
        {:error, exception}
    end
  end

  @doc """
  Generates a list of options for a currency list that can be used with `Phoenix.HTML.Form.options_for_select/2` or to create a `<datalist>`.

  ### Arguments

  * `options` is a `t:Keyword.t/0` list of options.

  ### Options

  * `:currencies`, `:locale`, `:collator` and `:mapper` are as for `Localize.HTML.Currency.select/3`.

  ### Returns

  * A list of `{display_name, currency_code}` tuples, or

  * `{:error, exception}` when an option is invalid.

  ### Examples

      iex> Localize.HTML.Currency.currency_options(currencies: [:USD, :EUR, :JPY], locale: :de)
      [{"EUR - Euro", "EUR"}, {"JPY - Japanischer Yen", "JPY"}, {"USD - US-Dollar", "USD"}]

  """
  @spec currency_options(select_options) :: list(tuple()) | {:error, Exception.t()}

  def currency_options(options \\ []) do
    with {:ok, options} <- validate_options(options) do
      build_currency_options(options)
    end
  end

  defp validate_options(options) do
    with {:ok, options} <- Options.merge(options, default_options()),
         {:ok, options} <- Options.locale(options),
         {:ok, options} <- Options.collator(options, & &1.name),
         {:ok, options} <- Options.function(options, :mapper),
         {:ok, options} <- Options.optional(options, :selected, &validate_currency/1) do
      Options.list(options, :currencies, &validate_currency/1)
    end
  end

  defp default_options do
    %{
      currencies: Localize.Currency.known_currency_codes(),
      locale: Localize.get_locale(),
      collator: :default,
      mapper: &{to_string(&1.code) <> " - " <> to_string(&1.name), to_string(&1.code)},
      selected: nil
    }
  end

  defp validate_currency(currency) do
    Localize.Currency.validate_currency(currency)
  end

  defp maybe_include_selected_currency(%{selected: nil} = options) do
    options
  end

  defp maybe_include_selected_currency(%{currencies: currencies, selected: selected} = options) do
    if Enum.any?(currencies, &(&1 == selected)) do
      options
    else
      Map.put(options, :currencies, [selected | currencies])
    end
  end

  defp build_currency_options(options) when is_map(options) do
    options = maybe_include_selected_currency(options)

    currencies = Map.fetch!(options, :currencies)
    collator = Map.fetch!(options, :collator)
    mapper = Map.fetch!(options, :mapper)
    locale = Map.fetch!(options, :locale)

    currencies
    |> Enum.map(fn code ->
      case Localize.Currency.currency_for_code(code, locale: locale) do
        {:ok, currency} -> currency
        _ -> %{code: to_string(code), name: to_string(code)}
      end
    end)
    |> collator.()
    |> Enum.map(&mapper.(&1))
  end
end
