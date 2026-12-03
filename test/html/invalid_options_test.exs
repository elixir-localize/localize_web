defmodule Localize.HTML.InvalidOptionsTest do
  # The select helpers run on the render path, so every invalid option
  # must come back as `{:error, exception}` rather than raising.
  use ExUnit.Case, async: true

  @garbage ["!!!", "", :"", %{}, 42, {:a}, [%{}], String.duplicate("x", 3000)]

  @helpers [
    {Localize.HTML.Currency, :currency_options, :currencies, []},
    {Localize.HTML.Locale, :locale_options, :locales, [locales: [:en, :fr]]},
    {Localize.HTML.Territory, :territory_options, :territories, []},
    {Localize.HTML.Unit, :unit_options, :units, []},
    {Localize.HTML.Subdivision, :subdivision_options, :territory, [territory: :us]},
    {Localize.HTML.Month, :month_options, :months, []}
  ]

  # Options a helper does not know are attributes of the select tag. Each
  # value phoenix_html would raise for is an error, and the shapes it takes
  # still render.
  @select_helpers [
    {Localize.HTML.Currency, [currencies: [:USD]]},
    {Localize.HTML.Locale, [locales: [:en]]},
    {Localize.HTML.Territory, [territories: [:AU]]},
    {Localize.HTML.Unit, [units: [:meter]]},
    {Localize.HTML.Subdivision, [territory: :us]},
    {Localize.HTML.Month, [months: [1]]}
  ]

  @bad_attributes [
    only: [:AU],
    foo: {1, 2},
    foo: %{a: 1},
    foo: [%{}],
    foo: ["a" | :b],
    foo: [256],
    foo: {:safe, [:a]},
    id: 3,
    class: [%{}],
    class: ["a" | "b"],
    data: ["a"],
    data: [{"bad name", "1"}],
    data: [x: {1}],
    prompt: {1},
    prompt: [disabled: true],
    prompt: [key: :not_text]
  ]

  @good_attributes [
    class: ["a", nil, false, ["b"]],
    data: [x: "1", y: true, nested: [z: "2"]],
    aria: [{"label", "Pick"}],
    title: ["iodata", ?!, {:safe, "<b>"}],
    title: {:safe, "safe"},
    title: ~D[2026-12-02],
    id: "picker",
    disabled: true,
    hidden: nil,
    prompt: "Choose",
    prompt: [key: "Choose", disabled: true]
  ]

  defp assert_error(result, label) do
    assert {:error, %{__exception__: true}} = result, "expected an error for #{label}"
  end

  for {module, options_fun, list_key, base} <- @helpers do
    describe "#{inspect(module)}" do
      test "returns an error for invalid :locale, :selected and :#{list_key}" do
        for key <- [:locale, :selected, unquote(list_key)],
            value <- @garbage,
            # Subdivision passes any atom or string :selected through, as
            # either form of a subdivision code is accepted.
            not (unquote(module) == Localize.HTML.Subdivision and key == :selected and
                   (is_atom(value) or is_binary(value))) do
          options = Keyword.put(unquote(base), key, value)
          label = "#{inspect(unquote(module))} #{key}: #{String.slice(inspect(value), 0, 20)}"

          assert_error(apply(unquote(module), unquote(options_fun), [options]), label)
          assert_error(unquote(module).select(:form, :field, options), label)
        end
      end

      test "returns an error for invalid :collator and :mapper" do
        for key <- [:collator, :mapper], value <- [nil, "x", fn -> :wrong_arity end] do
          options = Keyword.put(unquote(base), key, value)
          assert_error(apply(unquote(module), unquote(options_fun), [options]), "#{key}")
        end
      end

      test "returns an error for options that are not a keyword list" do
        for options <- [nil, %{}, "x", [1], {:a}] do
          assert_error(apply(unquote(module), unquote(options_fun), [options]), inspect(options))
          assert_error(unquote(module).select(:form, :field, options), inspect(options))
        end
      end
    end
  end

  test "Territory and Locale work with their default options" do
    assert [{_name, _code} | _] = Localize.HTML.Territory.territory_options()
    assert length(Localize.HTML.Territory.territory_options()) == 252
    assert [{_name, _code} | _] = Localize.HTML.Locale.locale_options(locale: :en)
  end

  test "Locale lists the locales configured for Localize by default" do
    codes =
      [locale: :en]
      |> Localize.HTML.Locale.locale_options()
      |> Enum.map(&elem(&1, 1))
      |> Enum.sort()

    # Localize 1.5 and later always list the root locale `:und` as
    # supported. It is not a language a visitor can choose, so the select
    # leaves it out.
    configured =
      (Localize.supported_locales() -- [:und])
      |> Enum.map(&to_string/1)
      |> Enum.sort()

    assert codes == configured
    refute "und" in codes
  end

  test "Locale renders each locale in itself with locale: :identity" do
    assert [{"English", "en"}, {"français", "fr"}] =
             Localize.HTML.Locale.locale_options(locales: [:en, :fr], locale: :identity)

    html =
      Localize.HTML.Locale.select(:form, :field, locales: [:fr], locale: :identity)
      |> Phoenix.HTML.safe_to_string()

    assert html =~ ~s(lang="fr")
  end

  test "Month rejects a CLDR calendar type in place of a calendar module" do
    for calendar <- [:gregorian, "gregorian", :hebrew, "islamic-umalqura", 42, Enum] do
      assert {:error, %Localize.UnknownCalendarError{}} =
               Localize.HTML.Month.month_options(calendar: calendar)

      assert {:error, %Localize.UnknownCalendarError{}} =
               Localize.HTML.Month.select(:form, :month, calendar: calendar)
    end
  end

  test "Month, Unit and Territory reject an unknown :style" do
    for module <- [Localize.HTML.Month, Localize.HTML.Unit, Localize.HTML.Territory] do
      assert {:error, %Localize.InvalidValueError{}} = module.select(:form, :field, style: :bogus)
    end
  end

  test "Month rejects a :year that is not an integer" do
    assert {:error, %Localize.InvalidValueError{}} =
             Localize.HTML.Month.month_options(year: "2026")
  end

  test "Subdivision rejects a :full_codes that is not a boolean" do
    assert {:error, %Localize.InvalidValueError{}} =
             Localize.HTML.Subdivision.subdivision_options(territory: :us, full_codes: "yes")
  end

  test "a selected value outside the list is added to it" do
    assert Enum.any?(
             Localize.HTML.Currency.currency_options(currencies: [:USD], selected: :EUR),
             fn {_name, code} -> code == "EUR" end
           )

    assert Enum.any?(
             Localize.HTML.Territory.territory_options(territories: [:US], selected: :FR),
             fn {_name, code} -> code == :FR end
           )

    assert Enum.any?(
             Localize.HTML.Unit.unit_options(units: [:meter], selected: :liter),
             fn {_name, code} -> code == "liter" end
           )
  end

  describe "select/3 attributes" do
    for {module, base} <- @select_helpers do
      test "#{inspect(module)} returns an error for an attribute phoenix_html cannot render" do
        for {key, value} <- @bad_attributes do
          options = unquote(base) ++ [{key, value}]
          label = "#{inspect(unquote(module))} #{key}: #{inspect(value)}"

          assert_error(unquote(module).select(:form, :field, options), label)
        end
      end

      test "#{inspect(module)} renders the attributes phoenix_html takes" do
        for {key, value} <- @good_attributes do
          options = unquote(base) ++ [{key, value}]

          assert {:safe, _} = unquote(module).select(:form, :field, options),
                 "expected #{key}: #{inspect(value)} to render"
        end
      end

      test "#{inspect(module)} returns an error for a form or field of the wrong type" do
        for {form, field} <- [
              {123, :field},
              {"form", :field},
              {%{}, :field},
              {:form, 1},
              {:form, {:a}}
            ] do
          assert_error(
            unquote(module).select(form, field, unquote(base)),
            "#{inspect(unquote(module))} #{inspect(form)}, #{inspect(field)}"
          )
        end
      end
    end
  end
end
