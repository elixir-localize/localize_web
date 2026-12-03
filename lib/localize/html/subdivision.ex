defmodule Localize.HTML.Subdivision do
  @moduledoc """
  Generates HTML `<select>` tags and option lists for the subdivisions of a territory — US states, Canadian provinces, French departments and so on.

  Subdivision codes in CLDR carry their territory: California is `:usca`, not `:ca`. The territory is stripped from the option value, so a form receives `"ca"` and stores the subdivision as it is written in an address. The `:full_codes` option keeps the CLDR form where the value must remain globally unique.

  """

  @type select_options :: [
          {:territory, atom() | binary()}
          | {:locale, Localize.locale() | Localize.LanguageTag.t()}
          | {:collator, function()}
          | {:mapper, (subdivision() -> String.t())}
          | {:selected, atom() | binary()}
          | {:prompt, String.t()}
          | {:full_codes, boolean()}
        ]

  @typedoc """
  Subdivision type passed to a collator for ordering in the select box.

  """
  @type subdivision :: %{
          subdivision_code: String.t(),
          full_code: atom(),
          name: String.t()
        }

  alias Localize.HTML.Options

  @omit_from_select_options [:territory, :locale, :mapper, :collator, :full_codes]

  @doc """
  Returns a `<select>` tag of the subdivisions of a territory.

  ### Arguments

  * `form` is a `t:Phoenix.HTML.Form.t/0`.

  * `field` is the field name in `form`.

  * `options` is a keyword list of options.

  ### Options

  * `:territory` is the territory whose subdivisions are listed, for example `:US`. Required.

  * `:locale` is any locale returned by `Localize.all_locale_ids/0`. The default is `Localize.get_locale/0`.

  * `:full_codes` keeps the CLDR subdivision code (`:usca`) as the option value rather than stripping the territory (`"ca"`). The default is `false`.

  * `:selected` is the subdivision to mark as selected. Accepts either form of the code.

  * `:collator` orders the subdivisions. The default sorts by localized name in the CLDR collation of the display locale, `:locale`.

  * `:mapper` builds each option from a `t:subdivision/0`. The default is `&{&1.name, &1.subdivision_code}`.

  * `:prompt` is a prompt displayed at the top of the select box.

  * Any other option is an attribute of the `<select>` tag, such as `:class` or `:data`. A value that cannot be an HTML attribute returns an error.

  ### Returns

  * A `t:Phoenix.HTML.safe/0` `<select>` tag, or

  * `{:error, exception}` when an option is invalid.

  ### Examples

      Localize.HTML.Subdivision.select(:address, :state, territory: :US)

      Localize.HTML.Subdivision.select(:address, :state, territory: :US, locale: :fr)

  """
  @spec select(
          form :: Phoenix.HTML.Form.t() | atom(),
          field :: Phoenix.HTML.Form.field() | atom(),
          select_options()
        ) :: Phoenix.HTML.safe() | {:error, Exception.t()}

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
          build_subdivision_options(options),
          select_options
        )

      {:error, exception} ->
        {:error, exception}
    end
  end

  @doc """
  Returns the subdivisions of a territory as a list of `{name, code}` tuples.

  ### Arguments

  * `options` is a `t:Keyword.t/0` list of options.

  ### Options

  * `:territory`, `:locale`, `:full_codes`, `:collator` and `:mapper` are as for `Localize.HTML.Subdivision.select/3`.

  ### Returns

  * A list of `{name, code}` tuples, or

  * `{:error, exception}` when an option is invalid.

  ### Examples

      iex> [{name, code} | _rest] = Localize.HTML.Subdivision.subdivision_options(territory: :US)
      iex> {name, code}
      {"Alabama", "al"}

  """
  @spec subdivision_options(select_options()) :: list(tuple()) | {:error, Exception.t()}

  def subdivision_options(options \\ []) do
    with {:ok, options} <- validate_options(options) do
      build_subdivision_options(options)
    end
  end

  defp default_options do
    %{
      territory: nil,
      locale: Localize.get_locale(),
      collator: :default,
      mapper: &{&1.name, &1.subdivision_code},
      full_codes: false,
      selected: nil
    }
  end

  defp validate_options(options) do
    with {:ok, options} <- Options.merge(options, default_options()),
         {:ok, options} <- Options.locale(options),
         {:ok, options} <- Options.one_of(options, :full_codes, [true, false]),
         {:ok, options} <- Options.collator(options, & &1.name),
         {:ok, options} <- Options.function(options, :mapper),
         {:ok, options} <- Options.optional(options, :selected, &validate_selected/1) do
      validate_territory(options)
    end
  end

  defp validate_territory(%{territory: nil}) do
    {:error,
     Localize.InvalidValueError.exception(
       value: nil,
       expected: :territory,
       allowed_values: :territories_with_subdivisions
     )}
  end

  defp validate_territory(%{territory: territory} = options) do
    with {:ok, territory} <- Localize.validate_territory(territory) do
      {:ok, Map.put(options, :territory, territory)}
    end
  end

  # Either form of a subdivision code is accepted and passed to the select
  # tag as is, so only its type is checked.
  defp validate_selected(selected) when is_atom(selected) or is_binary(selected) do
    {:ok, selected}
  end

  defp validate_selected(selected) do
    Options.invalid(selected, :subdivision)
  end

  # ── Building the options ─────────────────────────────────────────

  defp build_subdivision_options(%{territory: territory} = options) do
    territory
    |> subdivision_codes()
    |> Enum.map(&describe(&1, territory, options))
    |> options.collator.()
    |> Enum.map(options.mapper)
  end

  # `territory_subdivisions/0` is a containment tree: its keys are both
  # territories and subdivisions that themselves contain others. Only the
  # territory keys are wanted here, and a territory with no subdivisions at
  # all is an empty list rather than an error.
  defp subdivision_codes(territory) do
    Localize.SupplementalData.territory_subdivisions()
    |> Map.get(territory, [])
    |> List.wrap()
  end

  defp describe(full_code, territory, options) do
    %{
      full_code: full_code,
      subdivision_code: option_code(full_code, territory, options),
      name: name_for(full_code, territory, options.locale)
    }
  end

  defp option_code(full_code, _territory, %{full_codes: true}) do
    full_code
  end

  defp option_code(full_code, territory, _options) do
    strip_territory(full_code, territory)
  end

  # CLDR writes a subdivision code as its territory followed by the ISO 3166-2
  # code — `usca`, `frj`, `gbeng`. Every code under every real territory
  # carries its territory as a prefix, so stripping it is safe; the check is
  # kept so a future data shape cannot silently truncate a code.
  defp strip_territory(full_code, territory) do
    prefix =
      territory
      |> to_string()
      |> String.downcase()

    text = to_string(full_code)

    case String.split_at(text, String.length(prefix)) do
      {^prefix, rest} when rest != "" -> rest
      _other -> text
    end
  end

  # CLDR does not name every subdivision in every locale. Six of the 57 US
  # codes have no name in any locale — `usas`, `usgu`, `uspr` and the rest —
  # because CLDR models them as *territories* (American Samoa, Guam, Puerto
  # Rico), which have their own ISO 3166-1 codes. The chain is therefore:
  # the subdivision name, then the same name in the locale's parent, then the
  # territory display name, and finally the bare code.
  defp name_for(full_code, territory, locale) do
    with nil <- subdivision_name(full_code, locale),
         nil <- parent_subdivision_name(full_code, locale),
         nil <- territory_name(full_code, territory, locale) do
      to_string(full_code)
    end
  end

  defp subdivision_name(full_code, locale) do
    case Localize.Territory.Subdivision.subdivision_names_for(locale: locale) do
      {:ok, names} -> Map.get(names, full_code)
      {:error, _reason} -> nil
    end
  end

  defp parent_subdivision_name(full_code, locale) do
    case Localize.Locale.parent(locale) do
      {:ok, parent} -> subdivision_name(full_code, parent)
      {:error, _reason} -> nil
    end
  end

  # A subdivision code whose stripped form is itself an ISO 3166-1 territory
  # is named as that territory. Anything else has no territory to fall back to.
  defp territory_name(full_code, territory, locale) do
    full_code
    |> strip_territory(territory)
    |> Localize.validate_territory()
    |> territory_display_name(locale)
  end

  defp territory_display_name({:ok, territory}, locale) do
    case Localize.Territory.display_name(territory, locale: locale) do
      {:ok, name} -> name
      {:error, _no_name} -> nil
    end
  end

  defp territory_display_name({:error, _not_a_territory}, _locale) do
    nil
  end

  # Sorting by name has to be locale-aware: an alphabetical sort of French
  # names under an English collation puts accented names in the wrong place.
end
