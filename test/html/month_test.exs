defmodule Localize.HTML.Month.Test do
  use ExUnit.Case

  doctest Localize.HTML.Month

  @moduledoc """
  Covers month option labels when a non-default calendar module is requested.

  These tests keep the month list explicit; they do not cover deriving month counts
  from calendar years.
  """

  # Calendars of the shape Localize accepts: every `Calendar` callback
  # `Calendar.ISO`'s, and an `info/0` naming the CLDR calendar whose month
  # names they take. `PlainCalendar` has no `info/0`, so it cannot say what
  # its months are named.
  defmodule ISOCallbacks do
    @moduledoc false

    defmacro __using__(_options) do
      quote unquote: false do
        @behaviour Calendar

        for {name, arity} <- Calendar.behaviour_info(:callbacks) do
          arguments = Macro.generate_arguments(arity, __MODULE__)

          @impl true
          def unquote(name)(unquote_splicing(arguments)) do
            Calendar.ISO.unquote(name)(unquote_splicing(arguments))
          end
        end
      end
    end
  end

  defmodule HebrewCalendar do
    @moduledoc false
    use Localize.HTML.Month.Test.ISOCallbacks

    def info do
      %{cldr_calendar_type: :hebrew}
    end
  end

  defmodule PersianCalendar do
    @moduledoc false
    use Localize.HTML.Month.Test.ISOCallbacks

    def info do
      %{cldr_calendar_type: :persian}
    end
  end

  defmodule PlainCalendar do
    @moduledoc false
    use Localize.HTML.Month.Test.ISOCallbacks
  end

  @hebrew_calendar __MODULE__.HebrewCalendar
  @persian_calendar __MODULE__.PersianCalendar
  @plain_calendar __MODULE__.PlainCalendar

  describe "month_options/1" do
    test "uses Gregorian labels by default" do
      assert [{"January", 1}, {"December", 12}] =
               Localize.HTML.Month.month_options(
                 months: [1, 12],
                 locale: :en
               )
    end

    test "uses the requested calendar module for option labels" do
      assert [{"Tishri", 1}] =
               Localize.HTML.Month.month_options(
                 calendar: @hebrew_calendar,
                 months: [1],
                 locale: :en
               )

      assert [{"Farvardin", 1}] =
               Localize.HTML.Month.month_options(
                 calendar: @persian_calendar,
                 months: [1],
                 locale: :en
               )
    end

    test "refuses a calendar module that does not say what its months are named" do
      assert {:error, %Localize.UnknownCalendarError{}} =
               Localize.HTML.Month.month_options(
                 calendar: @plain_calendar,
                 months: [1],
                 locale: :en
               )
    end

    test "keeps the default month list explicit" do
      options =
        Localize.HTML.Month.month_options(
          calendar: @hebrew_calendar,
          locale: :en
        )

      assert length(options) == 12
      assert Enum.map(options, fn {_label, month} -> month end) == Enum.to_list(1..12)
    end
  end
end
