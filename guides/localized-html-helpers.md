# Localized HTML helpers

This guide covers the HTML form helpers provided by `localize_web` for generating `<select>` tags and option lists with localized display names.

## Overview

The HTML helpers generate `<select>` tags for currencies, territories, territory subdivisions, locales, units of measure, and months. Display names are localized according to the current or specified locale using CLDR data from the [Localize](https://hex.pm/packages/localize) library.

Each helper module provides two public functions:

* `select/3` — generates a complete `<select>` tag for use with Phoenix forms.

* `*_options/1` — returns a list of `{display_name, value}` tuples for use with `Phoenix.HTML.Form.options_for_select/2` or custom `<datalist>` elements.

Both return `{:error, exception}` for an invalid option, such as an unknown locale, currency or style, or options that are not a keyword list. They never raise, so a bad value cannot take down the page that renders them.

All helpers are also available through the `Localize.HTML` facade module with prefixed names (e.g., `Localize.HTML.territory_select/3`).

## Territory select

Displays territories with their Unicode flag emoji and localized name:

```elixir
iex> Localize.HTML.Territory.select(:my_form, :territory, selected: :AU)
...> |> Phoenix.HTML.safe_to_string()
...> |> String.contains?(~s(<option selected value="AU">🇦🇺 Australia</option>))
true
```

### Options

* `:territories` — a list of territory codes to include. The default is every current country and region from `Localize.Territory.individual_territories/0`.

* `:style` — the format of the territory name. Options are `:standard` (default), `:short`, and `:variant`.

* `:locale` — the locale used to localize territory names. The default is `Localize.get_locale/0`.

* `:selected` — the territory code to pre-select. The default is `nil`.

* `:prompt` — a prompt string displayed at the top of the select box.

* `:collator` — a function to sort territories. The default sorts by name in the collation of the display locale, so "Ägypten" sorts beside "Albanien" in German. Receives a list of `%{territory_code: atom, name: string, flag: string}` maps and returns the sorted list.

* `:mapper` — a function to produce the display text for each territory. The default is `&({&1.flag <> " " <> &1.name, &1.territory_code})`.

### Restricting the territory list

```elixir
iex> Localize.HTML.Territory.select(:my_form, :territory,
...>   territories: [:US, :GB, :AU, :CA, :NZ],
...>   selected: :AU
...> )
...> |> Phoenix.HTML.safe_to_string()
~s(<select id="my_form_territory" name="my_form[territory]"><option selected value="AU">🇦🇺 Australia</option><option value="CA">🇨🇦 Canada</option><option value="NZ">🇳🇿 New Zealand</option><option value="GB">🇬🇧 United Kingdom</option><option value="US">🇺🇸 United States</option></select>)
```

### Changing the display style

Short names, such as "US" instead of "United States":

```elixir
iex> Localize.HTML.Territory.territory_options(territories: [:US, :GB, :HK], style: :short)
[{"🇭🇰 Hong Kong", :HK}, {"🇬🇧 UK", :GB}, {"🇺🇸 US", :US}]
```

### Displaying in a different locale

Territory names in French, sorted in French collation:

```elixir
iex> Localize.HTML.Territory.select(:my_form, :territory, territories: [:DE, :ES, :EG], locale: "fr")
...> |> Phoenix.HTML.safe_to_string()
~s(<select id="my_form_territory" name="my_form[territory]"><option value="DE">🇩🇪 Allemagne</option><option value="EG">🇪🇬 Égypte</option><option value="ES">🇪🇸 Espagne</option></select>)
```

### Getting options without the select tag

```elixir
iex> Localize.HTML.Territory.territory_options(
...>   territories: [:US, :GB, :AU],
...>   locale: "fr"
...> )
[{"🇦🇺 Australie", :AU}, {"🇺🇸 États-Unis", :US}, {"🇬🇧 Royaume-Uni", :GB}]
```

## Subdivision select

Displays the subdivisions of a territory — US states, Canadian provinces, French regions — with their localized names:

```elixir
iex> Localize.HTML.Subdivision.select(:address, :state, territory: :US, selected: "ny")
...> |> Phoenix.HTML.safe_to_string()
...> |> String.contains?(~s(<option selected value="ny">New York</option>))
true
```

CLDR writes a subdivision code as its territory followed by the ISO 3166-2 code, so California is `:usca`. The territory is stripped from the option value, giving `"ca"` — the form receives the subdivision as it is written in an address.

### Options

* `:territory` — the territory whose subdivisions are listed, for example `:US`. Required.

* `:locale` — the locale used to localize subdivision names. The default is `Localize.get_locale/0`.

* `:full_codes` — keeps the CLDR code (`:usca`) as the option value rather than stripping the territory (`"ca"`). The default is `false`.

* `:selected` — the subdivision to pre-select. Accepts either form of the code.

* `:prompt` — a prompt string displayed at the top of the select box.

* `:collator` — a function to sort subdivisions. The default sorts by localized name in the collation of the display locale. Receives a list of `%{subdivision_code: string, full_code: atom, name: string}` maps.

* `:mapper` — a function to produce the display text for each subdivision. The default is `&({&1.name, &1.subdivision_code})`.

### Displaying in a different locale

French regions in French, the first three:

```elixir
iex> Localize.HTML.Subdivision.subdivision_options(territory: :FR, locale: :fr)
...> |> Enum.take(3)
[{"Auvergne-Rhône-Alpes", "ara"}, {"Bourgogne-Franche-Comté", "bfc"}, {"Bretagne", "bre"}]
```

Names are sorted for the requested locale rather than by ASCII order, so accented names appear where a reader of that language expects them.

### Mapping to your own identifiers

Where subdivisions are stored as foreign keys, the `:mapper` bridges the CLDR code to your own identifier:

```elixir
ids = Map.new(Repo.all(from s in State, select: {s.code, s.id}))

Localize.HTML.Subdivision.select(form, :state_id,
  territory: :US,
  mapper: &{&1.name, Map.get(ids, &1.subdivision_code)}
)
```

CLDR lists 57 US subdivisions — the 50 states plus DC, Puerto Rico, Guam and the other outlying areas — so a table seeded with only the 50 states leaves the rest unmapped.

### Getting options without the select tag

```elixir
iex> Localize.HTML.Subdivision.subdivision_options(territory: :CA)
...> |> Enum.take(3)
[{"Alberta", "ab"}, {"British Columbia", "bc"}, {"Manitoba", "mb"}]
```

## Currency select

Displays currencies with their code and localized name:

```elixir
iex> Localize.HTML.Currency.select(:my_form, :currency, selected: :USD)
...> |> Phoenix.HTML.safe_to_string()
...> |> String.contains?(~s(<option selected value="USD">USD - US Dollar</option>))
true
```

### Options

* `:currencies` — a list of currency codes to include. The default is all known currencies from `Localize.Currency.known_currency_codes/0`.

* `:locale` — the locale used to localize currency names. The default is `Localize.get_locale/0`.

* `:selected` — the currency code to pre-select. The default is `nil`.

* `:prompt` — a prompt string displayed at the top of the select box.

* `:collator` — a function to sort currencies. The default sorts by name in the collation of the display locale.

* `:mapper` — a function to produce the display text for each currency. The default is `&({&1.code <> " - " <> &1.name, &1.code})`.

### Restricting the currency list

```elixir
iex> Localize.HTML.Currency.select(:my_form, :currency,
...>   currencies: [:USD, :EUR, :GBP, :JPY],
...>   selected: :USD
...> )
...> |> Phoenix.HTML.safe_to_string()
~s(<select id="my_form_currency" name="my_form[currency]"><option value="GBP">GBP - British Pound</option><option value="EUR">EUR - Euro</option><option value="JPY">JPY - Japanese Yen</option><option selected value="USD">USD - US Dollar</option></select>)
```

### Getting options without the select tag

```elixir
iex> Localize.HTML.Currency.currency_options(
...>   currencies: [:USD, :EUR, :GBP],
...>   locale: "de"
...> )
[{"GBP - Britisches Pfund", "GBP"}, {"EUR - Euro", "EUR"}, {"USD - US-Dollar", "USD"}]
```

## Locale select

Displays locales with their localized display name:

```elixir
iex> Localize.HTML.Locale.select(:my_form, :locale, selected: "en")
...> |> Phoenix.HTML.safe_to_string()
...> |> String.contains?(~s(<option selected value="en">English</option>))
true
```

### Options

* `:locales` — a list of locale identifiers to include. The default is the locales configured for Localize, `Localize.supported_locales/0`, without the root locale `und` and the world English `en-001`.

* `:locale` — the locale used to localize display names. The default is `Localize.get_locale/0`. The special value `:identity` renders each locale's name in its own language.

* `:selected` — the locale identifier to pre-select. The default is `nil`.

* `:prompt` — a prompt string displayed at the top of the select box.

* `:collator` — a function to sort locales. The default sorts by display name in the collation of the display locale, or of the current locale for `locale: :identity`.

* `:mapper` — a function to produce the display text for each locale. Receives a map with `:display_name`, `:locale`, and `:language_tag` keys. The default is `&{&1.display_name, &1.locale}`.

### Identity mode

The `:identity` locale renders each option in its own language. This is useful for language-picker UIs where users should see their own language name regardless of the current page locale:

```elixir
iex> Localize.HTML.Locale.select(:my_form, :locale,
...>   locale: :identity,
...>   locales: [:en, :fr, :de, :ja],
...>   selected: "en"
...> )
...> |> Phoenix.HTML.safe_to_string()
~s(<select id="my_form_locale" name="my_form[locale]"><option lang="de" value="de">Deutsch</option><option lang="en" selected value="en">English</option><option lang="fr" value="fr">français</option><option lang="ja" value="ja">日本語</option></select>)
```

This renders "Deutsch", "English", "français" and "日本語", each in its own language and as that language writes its own name. Each `<option>` also receives a `lang` attribute set to its locale for proper browser rendering of non-Latin scripts.

### Restricting the locale list

```elixir
iex> Localize.HTML.Locale.select(:my_form, :locale,
...>   locales: [:en, :fr, :de, :es, :pt],
...>   selected: "en"
...> )
...> |> Phoenix.HTML.safe_to_string()
~s(<select id="my_form_locale" lang="en" name="my_form[locale]"><option selected value="en">English</option><option value="fr">French</option><option value="de">German</option><option value="pt">Portuguese</option><option value="es">Spanish</option></select>)
```

### Getting options without the select tag

```elixir
iex> Localize.HTML.Locale.locale_options(
...>   locales: [:en, :fr, :de],
...>   locale: :identity
...> )
[{"Deutsch", "de"}, {"English", "en"}, {"français", "fr"}]
```

## Unit select

Displays units of measure with their localized name:

```elixir
iex> Localize.HTML.Unit.select(:my_form, :unit, selected: :kilogram)
...> |> Phoenix.HTML.safe_to_string()
...> |> String.contains?(~s(<option selected value="kilogram">kilograms</option>))
true
```

### Options

* `:units` — a list of unit identifiers to include. The default is all known units grouped by category.

* `:style` — the style of unit name to display. Options are `:long` (default), `:short`, and `:narrow`.

* `:locale` — the locale used to localize unit names. The default is `Localize.get_locale/0`.

* `:selected` — the unit to pre-select. The default is `nil`.

* `:prompt` — a prompt string displayed at the top of the select box.

* `:collator` — a function to sort units. The default sorts by display name in the collation of the display locale.

* `:mapper` — a function to produce the display text for each unit. Receives a `{display_name, unit_code}` tuple. The default is the identity function.

### Different display styles

```elixir
iex> Localize.HTML.Unit.unit_options(units: [:kilogram, :meter], style: :long)
[{"kilograms", "kilogram"}, {"meters", "meter"}]

iex> Localize.HTML.Unit.unit_options(units: [:kilogram, :meter], style: :short)
[{"kg", "kilogram"}, {"m", "meter"}]

iex> Localize.HTML.Unit.unit_options(units: [:kilogram, :meter], style: :narrow)
[{"kg", "kilogram"}, {"m", "meter"}]
```

### Getting options without the select tag

```elixir
iex> Localize.HTML.Unit.unit_options(units: [:kilogram, :meter, :liter], style: :short, locale: "fr")
[{"kg", "kilogram"}, {"l", "liter"}, {"m", "meter"}]
```

## Month select

Displays month names from CLDR calendar data:

```elixir
iex> Localize.HTML.Month.select(:my_form, :month, months: [1, 2], selected: 1)
...> |> Phoenix.HTML.safe_to_string()
~s(<select id="my_form_month" name="my_form[month]"><option selected value="1">January</option><option value="2">February</option></select>)
```

### Options

* `:months` — a list of month numbers to include. The default is every month of `:year` in `:calendar`, as the calendar's `months_in_year/1` counts them: twelve in `Calendar.ISO`, thirteen in a Hebrew leap year.

* `:style` — the format of the month name. Options are `:wide` (default), `:abbreviated`, and `:narrow`.

* `:calendar` — the calendar module from which month names are derived, such as `Calendrical.Hebrew`. The default is `Calendar.ISO`. A CLDR calendar type such as `:hebrew` is not a calendar module and returns an error.

* `:year` — the year, in `:calendar`, whose months are listed when `:months` is not given. The default is the current year in that calendar.

* `:locale` — the locale used to localize month names. The default is `Localize.get_locale/0`.

* `:selected` — the month number to pre-select. The default is `nil`.

* `:prompt` — a prompt string displayed at the top of the select box.

* `:collator` — a function to sort months. The default preserves month order.

* `:mapper` — a function to produce the display text for each month. Receives a `{month_name, month_number}` tuple. The default is the identity function.

### Different display styles

```elixir
iex> Localize.HTML.Month.month_options(months: [1, 2], style: :wide)
[{"January", 1}, {"February", 2}]

iex> Localize.HTML.Month.month_options(months: [1, 2], style: :abbreviated)
[{"Jan", 1}, {"Feb", 2}]

iex> Localize.HTML.Month.month_options(months: [1, 2], style: :narrow)
[{"J", 1}, {"F", 2}]
```

### Getting options without the select tag

```elixir
iex> Localize.HTML.Month.month_options(months: [1, 2, 3], style: :abbreviated, locale: "de")
[{"Jan.", 1}, {"Feb.", 2}, {"März", 3}]

iex> length(Localize.HTML.Month.month_options())
12
```

## Language switcher

`Localize.HTML.LanguageSwitcher.language_switcher/1` renders links to the same page in each of its languages. It takes the map of locale to URL that `Localize.HTML.Hreflang.links/2` takes, or a list in the order to show the languages, so a page that declares its alternates for search engines offers them to readers from the same data:

```heex
<Localize.HTML.LanguageSwitcher.language_switcher
  urls={@alternates}
  current={@locale}
  label="Language"
/>
```

Each language is named in itself and cased for a menu, "Français", "العربية", "日本語", so a reader finds their own language whatever the page is in. Each link carries `hreflang`, `lang` and `dir`, so a screen reader reads it in the right voice and Arabic or Persian runs right to left, and the current language carries `aria-current="page"`. The current language is found as `Localize.Plug.PutLocale` matches a locale, so a page in `fr-CA` marks `fr`. The names come from each language's own data, which naming never loads: a language that is not one of Localize's `:supported_locales`, such as `fa`, is named in itself ("فارسی") once its data is in Localize's cache and the application has loaded it with `Localize.Locale.load_and_store/1`, once when it starts, and in the default locale's language until then. Localize downloads no locale at run time unless `:allow_runtime_locale_download` is `true`, so put the data there when the application is built, with `mix localize.download_locales fa`. The key `"x-default"` is left out.

`navigate` links with a live navigation, for a live session that serves every language. An application with markup of its own, flags or a dropdown, takes the entries from `Localize.HTML.LanguageSwitcher.links/2`:

```elixir
iex> {:ok, entries} = Localize.HTML.LanguageSwitcher.links(%{en: "/en", fr: "/fr"}, current: :fr)
iex> Enum.map(entries, &{&1.name, &1.lang, &1.current?})
[{"English", "en", false}, {"Français", "fr", true}]
```

A map is sorted by name in the current locale's collation. A list keeps its order, for a site that lists its languages in an order of its own, and an element of it may be a map whose keys other than `:locale` and `:url`, such as the page's title in that language, come back in the entry's `:data`:

```elixir
iex> {:ok, entries} =
...>   Localize.HTML.LanguageSwitcher.links(
...>     [%{locale: "fr", url: "/fr", title: "Accueil"}, {"en", "/en"}],
...>     current: :fr
...>   )
iex> Enum.map(entries, &{&1.name, &1.data})
[{"Français", %{title: "Accueil"}}, {"English", %{}}]
```

## Customizing display with mapper and collator

All select helpers accept `:mapper` and `:collator` options for full control over display text and sort order. The default collators sort names with `Localize.Collation` in the locale they are displayed in, so accented and non-Latin names appear where a reader of that language expects them rather than in byte order, where every accented capital followed Z.

### Custom mapper

The mapper function transforms each item into a `{display_text, value}` tuple for the select options:

Territory names without the flag:

```elixir
iex> Localize.HTML.Territory.select(:my_form, :territory,
...>   territories: [:AU, :NZ],
...>   mapper: fn territory ->
...>     {territory.name, territory.territory_code}
...>   end
...> )
...> |> Phoenix.HTML.safe_to_string()
~s(<select id="my_form_territory" name="my_form[territory]"><option value="AU">Australia</option><option value="NZ">New Zealand</option></select>)
```

### Custom collator

The collator function receives the full list of items and returns them in the desired order:

Territories sorted by code instead of name:

```elixir
iex> Localize.HTML.Territory.select(:my_form, :territory,
...>   territories: [:NZ, :AU, :FR],
...>   collator: fn territories ->
...>     Enum.sort_by(territories, & &1.territory_code)
...>   end
...> )
...> |> Phoenix.HTML.safe_to_string()
~s(<select id="my_form_territory" name="my_form[territory]"><option value="AU">🇦🇺 Australia</option><option value="FR">🇫🇷 France</option><option value="NZ">🇳🇿 New Zealand</option></select>)
```

### Combining mapper and collator

Currencies shown by code and name, sorted by code:

```elixir
iex> Localize.HTML.Currency.select(:my_form, :currency,
...>   currencies: [:USD, :EUR, :GBP],
...>   mapper: fn currency ->
...>     {"#{currency.code} - #{currency.name}", currency.code}
...>   end,
...>   collator: fn currencies ->
...>     Enum.sort_by(currencies, & &1.code)
...>   end
...> )
...> |> Phoenix.HTML.safe_to_string()
~s(<select id="my_form_currency" name="my_form[currency]"><option value="EUR">EUR - Euro</option><option value="GBP">GBP - British Pound</option><option value="USD">USD - US Dollar</option></select>)
```

## Using with Phoenix forms

The select helpers work with both Phoenix form structs and atom-based form names:

```elixir
iex> Localize.HTML.Territory.select(:my_form, :territory, territories: [:AU], selected: :AU)
...> |> Phoenix.HTML.safe_to_string()
~s(<select id="my_form_territory" name="my_form[territory]"><option selected value="AU">🇦🇺 Australia</option></select>)
```

```heex
<.form :let={f} for={@changeset} action={@action}>
  {Localize.HTML.Territory.select(f, :territory, selected: :AU)}
</.form>
```

## Using the facade module

The `Localize.HTML` facade module provides all helpers with prefixed names:

```elixir
Localize.HTML.territory_select(form, field, options)
Localize.HTML.territory_options(options)
Localize.HTML.currency_select(form, field, options)
Localize.HTML.currency_options(options)
Localize.HTML.locale_select(form, field, options)
Localize.HTML.locale_options(options)
Localize.HTML.unit_select(form, field, options)
Localize.HTML.unit_options(options)
Localize.HTML.subdivision_select(form, field, options)
Localize.HTML.subdivision_options(options)
Localize.HTML.month_select(form, field, options)
Localize.HTML.month_options(options)
```
