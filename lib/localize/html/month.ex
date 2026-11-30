defmodule Localize.HTML.Month do
  @moduledoc """
  Generates HTML `<select>` tags and option lists for localized month name display.

  Month names are sourced from CLDR calendar data and localized according to the current or specified locale. The display style (wide, abbreviated, narrow), calendar system, and sort order are all configurable.

  """

  @type select_options :: [
          {:months, [pos_integer(), ...]}
          | {:locale, Localize.locale() | Localize.LanguageTag.t()}
          | {:calendar, Calendar.calendar()}
          | {:year, Calendar.year()}
          | {:style, :wide | :abbreviated | :narrow}
          | {:collator, function()}
          | {:mapper, function()}
          | {:selected, pos_integer()}
        ]

  alias Localize.HTML.Options

  @omit_from_select_options [:months, :locale, :mapper, :collator, :calendar, :year, :style]

  @styles [:wide, :abbreviated, :narrow]

  @doc """
  Generates an HTML select tag for a month name list that can be used with a `Phoenix.HTML.Form.t`.

  ### Arguments

  * `form` is a `t:Phoenix.HTML.Form.t/0` form.

  * `field` is a `t:Phoenix.HTML.Form.field/0` field.

  * `options` is a `t:Keyword.t/0` list of options.

  ### Options

  * `:months` defines the list of month numbers, from 1 to 13, to be displayed. The default is `1..12`.

  * `:calendar` is the calendar module whose month names are shown, as `Localize.Calendar.months/2` takes it. The default is `Calendar.ISO`, which shows Gregorian names. Anything `Localize.Calendar.validate_calendar/1` refuses, including a CLDR calendar type such as `:hebrew`, returns an error.

  * `:year` is the year from which the number of months is derived. The default is the current year.

  * `:locale` defines the locale used to localise the month names. The default is the locale returned by `Localize.get_locale/0`.

  * `:style` is the format of the month name. The options are `:wide` (the default), `:abbreviated` and `:narrow`.

  * `:collator` is a function used to sort the months. The default collator preserves month order.

  * `:mapper` is a function that creates the text to be displayed in the select tag for each month. It receives a tuple `{month_name, month_number}`. The default is the identity function.

  * `:selected` identifies the month to be selected by default in the select tag. The default is `nil`.

  * `:prompt` is a prompt displayed at the top of the select box.

  ### Returns

  * A `t:Phoenix.HTML.safe/0` select tag, or

  * `{:error, exception}` when an option is invalid, or `Localize.Calendar.months/2` returns an error.

  ### Examples

      iex> Localize.HTML.Month.select(:my_form, :month, selected: 1)

  """
  @spec select(
          form :: Phoenix.HTML.Form.t(),
          field :: Phoenix.HTML.Form.field(),
          select_options
        ) :: Phoenix.HTML.safe() | {:error, Exception.t()}

  def select(form, field, options \\ []) do
    with {:ok, options} <- validate_options(options),
         {:ok, month_names} <- month_names(options) do
      select_options =
        options
        |> Map.drop(@omit_from_select_options)
        |> Map.to_list()

      month_options = build_month_options(options, month_names)
      PhoenixHTMLHelpers.Form.select(form, field, month_options, select_options)
    end
  end

  @doc """
  Generates a list of options for a month list that can be used with `Phoenix.HTML.Form.options_for_select/2` or to create a `<datalist>`.

  ### Arguments

  * `options` is a `t:Keyword.t/0` list of options.

  ### Options

  See `Localize.HTML.Month.select/3` for options.

  ### Returns

  * A list of `{month_name, month_number}` tuples, or

  * `{:error, exception}` when an option is invalid, or `Localize.Calendar.months/2` returns an error.

  """
  @spec month_options(select_options) :: list(tuple()) | {:error, Exception.t()}

  def month_options(options \\ []) do
    with {:ok, options} <- validate_options(options),
         {:ok, month_names} <- month_names(options) do
      build_month_options(options, month_names)
    end
  end

  defp validate_options(options) do
    with {:ok, options} <- Options.merge(options, default_options()),
         {:ok, options} <- Options.locale(options),
         {:ok, options} <- Options.one_of(options, :style, @styles),
         {:ok, options} <- Options.function(options, :collator),
         {:ok, options} <- Options.function(options, :mapper),
         {:ok, options} <- validate_calendar(options),
         {:ok, options} <- validate_year(options),
         {:ok, options} <- Options.optional(options, :selected, &validate_month/1) do
      Options.list(options, :months, &validate_month/1)
    end
  end

  defp default_options do
    %{
      months: Enum.to_list(1..12),
      locale: Localize.get_locale(),
      calendar: Calendar.ISO,
      year: Date.utc_today().year,
      style: :wide,
      collator: & &1,
      mapper: & &1,
      selected: nil
    }
  end

  # Localize decides what a calendar is: a CLDR calendar type such as
  # `:hebrew` is not one.
  defp validate_calendar(%{calendar: calendar} = options) do
    with :ok <- Localize.Calendar.validate_calendar(calendar) do
      {:ok, options}
    end
  end

  defp validate_year(%{year: year} = options) when is_integer(year), do: {:ok, options}
  defp validate_year(%{year: year}), do: Options.invalid(year, :year)

  # No calendar has more than 13 months.
  defp validate_month(month) when month in 1..13, do: {:ok, month}
  defp validate_month(month), do: Options.invalid(month, :month)

  # The calendar's month names in the locale, in the requested style, from
  # Localize's calendar data.
  defp month_names(options) do
    %{locale: locale, calendar: calendar, style: style} = options

    case Localize.Calendar.months(locale, calendar) do
      {:ok, %{format: %{^style => names}}} when is_map(names) ->
        {:ok, names}

      {:ok, _months} ->
        {:ok, %{}}

      {:error, exception} ->
        {:error, exception}
    end
  end

  defp build_month_options(options, month_names) do
    %{months: months, collator: collator, mapper: mapper} = options

    months
    |> Enum.map(fn month_number ->
      name = Map.get(month_names, month_number, "Month #{month_number}")
      {name, month_number}
    end)
    |> collator.()
    |> Enum.map(&mapper.(&1))
  end
end
