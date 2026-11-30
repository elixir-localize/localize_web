defmodule Localize.AcceptLanguageTest do
  use ExUnit.Case, async: true

  @moduledoc """
  Covers Accept-Language tokenization and best-match selection.

  These tests use real `Localize` locale validation and do not cover every
  malformed HTTP header shape.
  """

  alias Localize.AcceptLanguage

  doctest Localize.AcceptLanguage

  describe "tokenize/1" do
    test "simple single language" do
      assert [{1.0, "en"}] = AcceptLanguage.tokenize("en")
    end

    test "single language with region" do
      assert [{1.0, "en-US"}] = AcceptLanguage.tokenize("en-US")
    end

    test "multiple languages with quality values" do
      tokens = AcceptLanguage.tokenize("en-US,en;q=0.9,fr;q=0.8")
      assert [{1.0, "en-US"}, {0.9, "en"}, {0.8, "fr"}] = tokens
    end

    test "explicit q=1.0 treated same as implicit" do
      tokens = AcceptLanguage.tokenize("de;q=1.0, en;q=0.5")
      assert [{1.0, "de"}, {0.5, "en"}] = tokens
    end

    test "returns each range as the header wrote it, never normalized as text" do
      assert [{1.0, "zh-Hant-TW"}, {0.5, "EN"}] = AcceptLanguage.tokenize("zh-Hant-TW, EN;q=0.5")
    end

    test "reads a weight whatever the case of its name, and ignores other parameters" do
      assert [{1.0, "fr"}, {0.5, "en"}] = AcceptLanguage.tokenize("en;Q=0.5, fr;level=1")
      assert [] = AcceptLanguage.tokenize("en;q=0, fr;Q=2")
    end

    test "two-digit quality precision" do
      tokens = AcceptLanguage.tokenize("en-US;q=0.95,fr;q=0.85")
      assert [{0.95, "en-US"}, {0.85, "fr"}] = tokens
    end

    test "wildcard is filtered out" do
      tokens = AcceptLanguage.tokenize("fr-CH, fr;q=0.9, en;q=0.8, *;q=0.5")
      assert [{1.0, "fr-CH"}, {0.9, "fr"}, {0.8, "en"}] = tokens
    end

    test "wildcard-only header returns empty list" do
      assert [] = AcceptLanguage.tokenize("*")
    end

    test "wildcard with q=0 is filtered out" do
      tokens = AcceptLanguage.tokenize("fr;q=0.9, *;q=0")
      assert [{0.9, "fr"}] = tokens
    end

    test "language tags with q=0 are filtered out" do
      assert [{0.5, "en"}] = AcceptLanguage.tokenize("fr;q=0,en;q=0.5")
    end

    test "language tags with q greater than 1 are filtered out" do
      assert [{1.0, "fr"}] = AcceptLanguage.tokenize("en;q=2,fr;q=1")
    end

    test "spaces after commas and around values" do
      tokens = AcceptLanguage.tokenize("de, en;q=0.5")
      assert [{1.0, "de"}, {0.5, "en"}] = tokens
    end

    test "spaces everywhere" do
      tokens = AcceptLanguage.tokenize("de-de, de;q=0.75, en-us;q=0.50, en;q=0.25")
      assert [{1.0, "de-de"}, {0.75, "de"}, {0.50, "en-us"}, {0.25, "en"}] = tokens
    end

    test "multiple languages at same quality sorted by quality descending" do
      tokens = AcceptLanguage.tokenize("en;q=0.5, fr;q=0.5, de;q=0.5")
      assert Enum.all?(tokens, fn {q, _} -> q == 0.5 end)
      assert length(tokens) == 3
    end

    test "many languages with granular quality values" do
      header =
        "en,ja;q=0.9,fr;q=0.8,de;q=0.7,es;q=0.6,it;q=0.5,nl;q=0.4,sv;q=0.3,nb;q=0.2,da;q=0.1"

      tokens = AcceptLanguage.tokenize(header)
      assert length(tokens) == 10
      assert {1.0, "en"} = hd(tokens)
      assert {0.1, "da"} = List.last(tokens)
    end

    test "script subtags preserved" do
      tokens = AcceptLanguage.tokenize("zh-Hans,zh-Hant-HK;q=0.9,sr-Latn;q=0.8")
      assert [{1.0, "zh-Hans"}, {0.9, "zh-Hant-HK"}, {0.8, "sr-Latn"}] = tokens
    end

    test "Norwegian variants" do
      tokens = AcceptLanguage.tokenize("nb,no;q=0.8,nn;q=0.6,en-us;q=0.4,en;q=0.2")
      assert [{1.0, "nb"}, {0.8, "no"}, {0.6, "nn"}, {0.4, "en-us"}, {0.2, "en"}] = tokens
    end

    test "no quality values at all" do
      tokens = AcceptLanguage.tokenize("de,fr,it,en")
      assert Enum.all?(tokens, fn {q, _} -> q == 1.0 end)
      assert length(tokens) == 4
    end

    test "mixed case region subtags are lowercased" do
      tokens = AcceptLanguage.tokenize("zh-CN,en-US;q=0.5")
      assert [{1.0, "zh-CN"}, {0.5, "en-US"}] = tokens
    end

    test "underscore in locale tag (non-standard but common)" do
      tokens = AcceptLanguage.tokenize("en_US, en")
      assert length(tokens) == 2
    end

    test "three-letter language code" do
      tokens = AcceptLanguage.tokenize("ast,es;q=0.9,en;q=0.5")
      assert [{1.0, "ast"}, {0.9, "es"}, {0.5, "en"}] = tokens
    end

    test "numeric region code es-419" do
      tokens = AcceptLanguage.tokenize("es-419,es;q=0.9,en;q=0.8")
      assert [{1.0, "es-419"}, {0.9, "es"}, {0.8, "en"}] = tokens
    end

    test "empty string returns empty list" do
      assert [] = AcceptLanguage.tokenize("")
    end

    test "duplicate language tags with different q values" do
      tokens = AcceptLanguage.tokenize("en-gb,en;q=0.7,en;q=0.3")
      assert length(tokens) == 3
      assert {1.0, "en-gb"} = hd(tokens)
    end

    test "Chrome reduced accept-language (single entry)" do
      assert [{1.0, "en-US"}] = AcceptLanguage.tokenize("en-US")
    end

    test "complex real-world header with many entries" do
      header =
        "es-ES,es;q=0.9,en-US;q=0.8,en;q=0.7,es-MX;q=0.6,es-es;q=0.4,es;q=0.3,en-us;q=0.2,en;q=0.1"

      tokens = AcceptLanguage.tokenize(header)
      assert length(tokens) == 9
      assert {1.0, "es-ES"} = hd(tokens)
    end

    test "semicolon-only malformed header does not crash" do
      tokens = AcceptLanguage.tokenize(";")
      assert is_list(tokens)
    end

    test "trailing semicolon on tag does not crash" do
      tokens = AcceptLanguage.tokenize("en;")
      assert is_list(tokens)
    end

    test "duplicate q= parameter on a tag uses the first weight" do
      # Malformed but seen in real-world headers — `q=` appears twice.
      # Per RFC 9110 §5.3 duplicates are invalid; the parser takes the
      # first weight rather than crashing.
      tokens = AcceptLanguage.tokenize("ja-JP,ja;q=0.9;q=0.9,en;q=0.8;q=0.8")
      assert [{1.0, "ja-JP"}, {0.9, "ja"}, {0.8, "en"}] = tokens
    end
  end

  describe "parse/1" do
    test "parses valid languages" do
      {:ok, results} = AcceptLanguage.parse("en-US,fr;q=0.8")
      assert length(results) == 2

      [{1.0, en_result}, {0.8, fr_result}] = results
      assert {:ok, %Localize.LanguageTag{}} = en_result
      assert {:ok, %Localize.LanguageTag{}} = fr_result
    end

    test "marks invalid languages as errors" do
      {:ok, results} = AcceptLanguage.parse("en,!!!")
      assert length(results) == 2

      [{1.0, en_result}, {1.0, invalid_result}] = results
      assert {:ok, %Localize.LanguageTag{}} = en_result
      assert {:error, _} = invalid_result
    end

    test "handles script subtags" do
      {:ok, results} = AcceptLanguage.parse("zh-Hans,en;q=0.5")
      [{1.0, zh_result}, {0.5, en_result}] = results
      assert {:ok, %Localize.LanguageTag{}} = zh_result
      assert {:ok, %Localize.LanguageTag{}} = en_result
    end
  end

  describe "best_match/1" do
    test "returns best matching locale for simple header" do
      assert {:ok, %Localize.LanguageTag{language: :en}} =
               AcceptLanguage.best_match("en-US,fr;q=0.8")
    end

    test "returns best matching locale for complex header" do
      assert {:ok, %Localize.LanguageTag{language: :fr}} =
               AcceptLanguage.best_match("fr-CH, fr;q=0.9, en;q=0.8, de;q=0.7")
    end

    test "selects highest quality match" do
      assert {:ok, %Localize.LanguageTag{language: :fr}} =
               AcceptLanguage.best_match("de;q=0.7, fr;q=0.9, en;q=0.8")
    end

    test "returns error for wildcard-only" do
      assert {:error, _} = AcceptLanguage.best_match("*")
    end

    test "returns error when all language tags have q=0" do
      assert {:error, _} = AcceptLanguage.best_match("fr;q=0,en;q=0")
    end

    test "ignores out-of-range q values when selecting a match" do
      assert {:ok, %Localize.LanguageTag{language: :fr}} =
               AcceptLanguage.best_match("en;q=2,fr;q=1")
    end

    test "returns error for completely invalid header" do
      assert {:error, _} = AcceptLanguage.best_match("!!!")
    end

    test "skips invalid entries and matches valid ones" do
      assert {:ok, %Localize.LanguageTag{language: :en}} =
               AcceptLanguage.best_match("!!!,en;q=0.5")
    end

    test "handles German from host-style header" do
      assert {:ok, %Localize.LanguageTag{language: :de}} =
               AcceptLanguage.best_match("de-DE,de;q=0.9,en;q=0.5")
    end

    test "handles many languages with falling quality" do
      header = "en,ja;q=0.9,fr;q=0.8,de;q=0.7,es;q=0.6"

      assert {:ok, %Localize.LanguageTag{language: :en}} =
               AcceptLanguage.best_match(header)
    end

    test "handles Norwegian bokmal" do
      assert {:ok, %Localize.LanguageTag{}} =
               AcceptLanguage.best_match("nb,no;q=0.8,en;q=0.5")
    end

    test "handles Chinese simplified" do
      assert {:ok, %Localize.LanguageTag{language: :zh}} =
               AcceptLanguage.best_match("zh-CN,zh;q=0.9,en;q=0.5")
    end

    test "handles Chinese traditional" do
      assert {:ok, %Localize.LanguageTag{language: :zh}} =
               AcceptLanguage.best_match("zh-TW,zh;q=0.9,en;q=0.5")
    end

    test "handles script subtag zh-Hans" do
      assert {:ok, %Localize.LanguageTag{language: :zh}} =
               AcceptLanguage.best_match("zh-Hans,en;q=0.5")
    end

    test "handles French Swiss with fallback chain" do
      assert {:ok, %Localize.LanguageTag{language: :fr}} =
               AcceptLanguage.best_match("fr-CH,fr;q=0.9,en;q=0.8,de;q=0.7")
    end

    test "skips unsupported Romanian and matches en-us" do
      {:ok, locale} = AcceptLanguage.best_match("ro-RO,ro;q=0.8,en-us;q=0.6,en-gb;q=0.4,en;q=0.2")
      assert %{language: :en, territory: :US, matched_locale_id: :en} = locale
    end

    test "skips unsupported Polish and matches de-DE" do
      {:ok, locale} = AcceptLanguage.best_match("pl,de-DE;q=0.9,de;q=0.8,en;q=0.7")
      assert %{language: :de, territory: :DE, matched_locale_id: :de} = locale
    end

    test "skips unsupported es-419 and es and matches en" do
      {:ok, locale} = AcceptLanguage.best_match("es-419,es;q=0.9,en;q=0.8")
      assert %{language: :en, matched_locale_id: :en} = locale
    end

    test "skips unsupported es-ES and matches fr-CH to fr" do
      {:ok, locale} = AcceptLanguage.best_match("es-ES,fr-CH;q=0.9,en;q=0.8")
      assert %{language: :fr, territory: :CH, matched_locale_id: :fr} = locale
    end

    test "returns the supported locale when CLDR matches gsw-CH to de" do
      {:ok, locale} = AcceptLanguage.best_match("gsw-CH,fr;q=0.9")
      assert %{language: :de, matched_locale_id: :de} = locale
    end

    test "presents a request that names no language in the served language and its territory" do
      {:ok, australian} = Localize.validate_locale("en-AU")
      {:ok, french} = Localize.validate_locale("fr-FR")
      assert AcceptLanguage.best_match("und-AU") == {:ok, australian}
      assert AcceptLanguage.best_match("und-FR") == {:ok, french}

      assert {:ok, %{canonical_locale_id: "en-AU", matched_locale_id: :en}} =
               AcceptLanguage.best_match("und-AU")
    end

    test "returns an error when pt-BR and ko match no supported locale" do
      assert {:error, %Localize.UnknownLocaleError{}} =
               AcceptLanguage.best_match("pt-BR,ko;q=0.9")
    end

    test "handles header with low self-rating" do
      {:ok, locale} = AcceptLanguage.best_match("en-us;q=0.5")
      assert locale.language == :en
    end

    test "handles reversed specific/generic ordering" do
      {:ok, locale} = AcceptLanguage.best_match("fr,fr-fr;q=0.8,en-us;q=0.5,en;q=0.3")
      assert locale.language == :fr
    end

    test "handles many entries with duplicates and mixed case" do
      header = "es-ES,es;q=0.9,en-US;q=0.8,en;q=0.7,es-MX;q=0.6"

      {:ok, locale} = AcceptLanguage.best_match(header)
      assert %{language: :en, territory: :US, matched_locale_id: :en} = locale
    end

    test "handles empty string" do
      assert {:error, _} = AcceptLanguage.best_match("")
    end

    test "handles header with only invalid entries" do
      assert {:error, _} = AcceptLanguage.best_match("!!!,@@@")
    end

    test "returns first valid locale when invalid entries precede valid ones" do
      {:ok, locale} = AcceptLanguage.best_match("xyz-99,en;q=0.5")
      assert locale.language == :en
    end

    test "handles Firefox-style header with many locales" do
      header =
        "en-US,mr-IN;q=0.9,zh-Hans-CN;q=0.8,fr-FR;q=0.7,hi-IN;q=0.6,ur-IN;q=0.5,zh-Hant-TW;q=0.4,ru-RU;q=0.3,bn-BD;q=0.2,uk-UA;q=0.1"

      {:ok, locale} = AcceptLanguage.best_match(header)
      assert locale.language == :en
    end

    test "handles German chain with Norwegian" do
      header = "de-de,de;q=0.8,en-us;q=0.7,en;q=0.5,en-gb;q=0.3,nb;q=0.2"

      {:ok, locale} = AcceptLanguage.best_match(header)
      assert locale.language == :de
    end

    test "handles malformed header with duplicate q= parameters" do
      # Regression: `"ja;q=0.9;q=0.9"` previously crashed with a
      # CaseClauseError because `String.split("ja;q=0.9;q=0.9", ";q=")`
      # yields three elements. Now it uses the first weight.
      assert {:ok, %Localize.LanguageTag{language: :ja}} =
               AcceptLanguage.best_match(" ja-JP,ja;q=0.9;q=0.9,en;q=0.8;q=0.8")
    end
  end

  describe "best_match/2 with a list of supported locales" do
    test "returns the entry that matched, not the tag in the header" do
      {:ok, english} = Localize.validate_locale("en")

      assert AcceptLanguage.best_match("en-AU", supported: ["en", "de"]) == {:ok, english}
    end

    test "passes over a tag that matches no entry for the next tag" do
      assert {:ok, %Localize.LanguageTag{matched_locale_id: :fr}} =
               AcceptLanguage.best_match("de-CH,fr;q=0.8", supported: ["en", "fr"])
    end

    test "matches across a close language, as CLDR does" do
      assert {:ok, %Localize.LanguageTag{matched_locale_id: :de}} =
               AcceptLanguage.best_match("gsw", supported: ["en", "de"])
    end

    test "does not fall back to an entry in another language" do
      assert {:error, %Localize.UnknownLocaleError{}} =
               AcceptLanguage.best_match("de-CH", supported: ["en"])

      assert {:error, %Localize.UnknownLocaleError{}} =
               AcceptLanguage.best_match("und", supported: ["en", "fr"])
    end

    # The threshold is Localize's own, `Localize.LanguageTag.default_distance/0`,
    # by which `Localize.validate_locale/1` negotiates: another script is not
    # a match, while CLDR's close pairs and regional variants are.
    test "does not match an entry in another script" do
      for {header, supported} <- [{"zh-TW", ["zh-Hans"]}, {"az-Cyrl", ["az"]}] do
        assert {:error, %Localize.UnknownLocaleError{}} =
                 AcceptLanguage.best_match(header, supported: supported),
               header
      end

      assert {:ok, %Localize.LanguageTag{matched_locale_id: :en}} =
               AcceptLanguage.best_match("zh-TW,en;q=0.5", supported: ["zh-Hans", "en"])
    end

    test "matches CLDR's close pairs and regional variants" do
      for {header, supported, entry} <- [
            {"sr-Latn", ["sr", "en"], "sr"},
            {"no", ["nb", "en"], "nb"},
            {"pt-BR", ["pt-PT", "en"], "pt-PT"},
            {"en-US", ["en-GB", "fr"], "en-GB"}
          ] do
        assert {header, AcceptLanguage.supported_entry(header, supported)} ==
                 {header, {:ok, entry}}
      end
    end

    test "matches a validated root only to the root" do
      {:ok, root} = Localize.validate_locale("und")

      assert {:error, _no_match} = AcceptLanguage.supported_match(root, ["en", "fr"])

      assert {:ok, %Localize.LanguageTag{matched_locale_id: :und}} =
               AcceptLanguage.supported_match(root, nil)
    end

    test "matches only the entries, not every configured locale" do
      assert {:ok, %Localize.LanguageTag{matched_locale_id: :fr}} =
               AcceptLanguage.best_match("fr")

      assert {:error, %Localize.UnknownLocaleError{}} =
               AcceptLanguage.best_match("fr", supported: ["en", "de"])
    end

    test "matches the root locale only when the list holds it" do
      assert {:ok, %Localize.LanguageTag{matched_locale_id: :und}} =
               AcceptLanguage.best_match("und", supported: ["en", "und"])
    end

    test "takes atoms and tags as entries, and returns a tag entry as it stands" do
      {:ok, german} = Localize.validate_locale("de")

      assert {:ok, ^german} = AcceptLanguage.best_match("de-AT", supported: [:fr, german])

      assert {:ok, %Localize.LanguageTag{matched_locale_id: :fr}} =
               AcceptLanguage.best_match("fr-CA", supported: [:fr, german])
    end

    test "matches nothing against an empty list" do
      assert {:error, %Localize.UnknownLocaleError{}} =
               AcceptLanguage.best_match("en", supported: [])
    end

    test "matches against the configured locales when :supported is nil" do
      assert AcceptLanguage.best_match("en-US,fr;q=0.8", supported: nil) ==
               AcceptLanguage.best_match("en-US,fr;q=0.8")
    end

    test "returns an error for a :supported that is not a list" do
      for supported <- ["en", :en, %{}, 1] do
        assert {:error, %Localize.InvalidValueError{}} =
                 AcceptLanguage.best_match("en", supported: supported)
      end
    end

    test "returns an error for options that are not a list" do
      for options <- [nil, "en", %{supported: ["en"]}] do
        assert {:error, %Localize.InvalidValueError{}} = AcceptLanguage.best_match("en", options)
      end
    end

    test "skips an entry that is not a locale" do
      assert {:ok, %Localize.LanguageTag{matched_locale_id: :fr}} =
               AcceptLanguage.best_match("fr", supported: ["!!!", "", nil, 1, "fr"])
    end
  end
end
