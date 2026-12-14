defmodule Localize.HTML.HreflangTest do
  use ExUnit.Case, async: true

  doctest Localize.HTML.Hreflang

  alias Localize.HTML.Hreflang

  defp render(alternates, options \\ []) do
    case Hreflang.links(alternates, options) do
      {:ok, safe} -> Phoenix.HTML.safe_to_string(safe)
      other -> other
    end
  end

  describe "locales that real sites get wrong" do
    # Each of these was observed in the hreflang of a major brand while
    # measuring the web. Emitting them verbatim produces markup that every
    # consumer ignores without complaint.
    test "an invented region is an error" do
      assert {:error, %Localize.InvalidLocaleError{}} =
               Hreflang.links(%{"sq-KS" => "https://example.com/"})

      assert {:error, %Localize.InvalidLocaleError{}} =
               Hreflang.links(%{"es-SP" => "https://example.com/"})
    end

    test "a tag that is not a locale is an error" do
      assert {:error, %Localize.InvalidLocaleError{}} =
               Hreflang.links(%{"tc" => "https://example.com/"})
    end

    test "an underscore is canonicalised to a hyphen" do
      # Validation alone does not catch this: Localize accepts the POSIX
      # spelling, but BCP 47 and therefore hreflang require a hyphen.
      assert render(%{"es_MX" => "https://example.com/mx/"}) =~ ~s|hreflang="es-MX"|
      assert render(%{"pt_BR" => "https://example.com/br/"}) =~ ~s|hreflang="pt-BR"|
    end

    test "casing is canonicalised" do
      assert render(%{"en-us" => "https://example.com/"}) =~ ~s|hreflang="en-US"|
    end

    test "canonicalisation can be turned off" do
      assert render(%{"en-us" => "https://example.com/"}, canonicalize: false) =~
               ~s|hreflang="en-us"|
    end
  end

  describe "urls" do
    test "a relative url is an error" do
      assert {:error, %Localize.RelativeUrlError{}} = Hreflang.links(%{"de" => "/de/"})
      assert {:error, %Localize.RelativeUrlError{}} = Hreflang.links(%{"de" => "example.com/de"})
    end

    test "the error names the url and the locale" do
      {:error, error} = Hreflang.links(%{"de" => "/de/"})

      assert error.url == "/de/"
      assert error.locale == "de"
      assert Exception.message(error) =~ "not fully qualified"
    end

    test "http and https are both accepted" do
      assert render(%{"de" => "http://example.com/de/"}) =~ ~s|href="http://example.com/de/"|
      assert render(%{"de" => "https://example.com/de/"}) =~ ~s|href="https://example.com/de/"|
    end
  end

  describe "x-default" do
    test "is emitted verbatim rather than canonicalised" do
      # Localize parses it as a private-use subtag and would render it as
      # "-x-default", which is not what the hreflang spec reserves.
      assert render(%{"x-default" => "https://example.com/"}) =~ ~s|hreflang="x-default"|
    end

    test "is ordered after the alternatives" do
      html =
        render(%{
          "x-default" => "https://example.com/",
          "de" => "https://example.com/de/",
          "en" => "https://example.com/en/"
        })

      # x-default is the fallback, so it belongs after the alternatives it
      # falls back from.
      positions =
        for locale <- ~w(de en x-default) do
          {position, _length} = :binary.match(html, ~s|hreflang="#{locale}"|)
          {locale, position}
        end

      assert positions == Enum.sort_by(positions, &elem(&1, 1))
      assert {"x-default", _position} = List.last(positions)
    end

    test "its url is still required to be absolute" do
      assert {:error, %Localize.RelativeUrlError{}} = Hreflang.links(%{"x-default" => "/"})
    end
  end

  describe "rendering" do
    test "nil produces no tags" do
      assert {:ok, {:safe, []}} = Hreflang.links(nil)
    end

    test "an empty map produces no tags" do
      assert render(%{}) == ""
    end

    test "output is stable across calls" do
      alternates = %{
        "fr" => "https://example.com/fr/",
        "de" => "https://example.com/de/",
        "en" => "https://example.com/"
      }

      assert render(alternates) == render(alternates)
    end

    test "every locale is annotated, including the current one" do
      # Search engines require the set to be self-referential.
      html =
        render(%{
          "en" => "https://example.com/",
          "de" => "https://example.com/de/",
          "fr" => "https://example.com/fr/"
        })

      for locale <- ~w(en de fr) do
        assert html =~ ~s|hreflang="#{locale}"|
      end

      assert html =~ ~s|rel="alternate"|
    end

    test "the first bad entry stops the render" do
      assert {:error, %Localize.InvalidLocaleError{}} =
               Hreflang.links(%{"de" => "https://example.com/de/", "es-SP" => "https://x.test/"})
    end
  end

  describe "alternates/2" do
    test "returns the validated set as {hreflang, url} pairs, sorted, x-default last" do
      assert Hreflang.alternates(%{
               "x-default" => "https://example.com/",
               "fr" => "https://example.com/fr/",
               :de => "https://example.com/de/",
               "zh_hant" => "https://example.com/tw/",
               "en-us" => "https://example.com/"
             }) ==
               {:ok,
                [
                  {"de", "https://example.com/de/"},
                  {"en-US", "https://example.com/"},
                  {"fr", "https://example.com/fr/"},
                  {"zh-Hant", "https://example.com/tw/"},
                  {"x-default", "https://example.com/"}
                ]}
    end

    test "takes a validated tag, the x-default atom and a URI struct" do
      {:ok, german} = Localize.validate_locale("de")

      assert Hreflang.alternates(%{
               german => URI.parse("https://example.com/de/"),
               :"x-default" => "https://example.com/"
             }) ==
               {:ok, [{"de", "https://example.com/de/"}, {"x-default", "https://example.com/"}]}
    end

    test "keeps what was supplied with canonicalize: false" do
      assert Hreflang.alternates(%{"en-us" => "https://example.com/"}, canonicalize: false) ==
               {:ok, [{"en-us", "https://example.com/"}]}
    end

    test "is what links/2 renders" do
      alternates = %{"fr" => "https://example.com/fr/", "x-default" => "https://example.com/"}
      {:ok, pairs} = Hreflang.alternates(alternates)
      html = render(alternates)

      for {hreflang, url} <- pairs do
        assert html =~ ~s|href="#{url}" hreflang="#{hreflang}"|
      end
    end

    test "returns no pairs for nil or an empty map" do
      assert Hreflang.alternates(nil) == {:ok, []}
      assert Hreflang.alternates(%{}) == {:ok, []}
    end
  end

  describe "a list of {locale, url} pairs" do
    @site_order [
      {"fa", "https://example.com/fa/"},
      {"en", "https://example.com/"},
      {"x-default", "https://example.com/"},
      {"de", "https://example.com/de/"}
    ]

    test "keeps the order it is given in, x-default included" do
      assert Hreflang.alternates(@site_order) == {:ok, @site_order}

      assert Hreflang.alternates(es_MX: "https://example.com/mx/", en: "https://example.com/") ==
               {:ok, [{"es-MX", "https://example.com/mx/"}, {"en", "https://example.com/"}]}
    end

    test "is rendered by links/2 in the same order" do
      html = render(@site_order)
      hreflangs = Regex.scan(~r/hreflang="([^"]+)"/, html, capture: :all_but_first)
      assert List.flatten(hreflangs) == ["fa", "en", "x-default", "de"]
    end

    test "leaves out an entry that is not valid with invalid: :skip, keeping the order of the rest" do
      ExUnit.CaptureLog.capture_log(fn ->
        send(
          self(),
          {:result, Hreflang.alternates([{"es-SP", "/x"} | @site_order], invalid: :skip)}
        )
      end)

      assert_received {:result, {:ok, @site_order}}

      assert {:error, %{__exception__: true}} =
               Hreflang.alternates([{"es-SP", "/x"} | @site_order])
    end

    test "returns no pairs for an empty list" do
      assert Hreflang.alternates([]) == {:ok, []}
    end
  end

  describe "invalid: :skip" do
    @mixed %{
      "en" => "https://example.com/",
      "es-SP" => "https://example.com/es/",
      "de" => "/de/",
      "fr" => "https://example.com/fr/"
    }

    test "leaves out and logs each entry that is not valid" do
      log =
        ExUnit.CaptureLog.capture_log(fn ->
          send(self(), {:result, Hreflang.alternates(@mixed, invalid: :skip)})
        end)

      assert_received {:result,
                       {:ok, [{"en", "https://example.com/"}, {"fr", "https://example.com/fr/"}]}}

      assert log =~ "es-SP"
      assert log =~ "/de/"
    end

    test "renders the valid entries with links/2" do
      ExUnit.CaptureLog.capture_log(fn ->
        send(self(), {:html, render(@mixed, invalid: :skip)})
      end)

      assert_received {:html, html}
      assert html =~ ~s|hreflang="en"|
      assert html =~ ~s|hreflang="fr"|
      refute html =~ "es-SP"
      refute html =~ "/de/"
    end

    test "fails the set on the first bad entry by default and with invalid: :error" do
      assert {:error, %{__exception__: true}} = Hreflang.alternates(@mixed)
      assert {:error, %{__exception__: true}} = Hreflang.alternates(@mixed, invalid: :error)
    end
  end

  describe "input it cannot use" do
    test "returns an error, never raises, for a value or option it cannot use" do
      for {alternates, options} <- [
            {"https://example.com/", []},
            {["en"], []},
            {[{"en", "https://example.com/"}, :fr], []},
            {[{"en", "https://example.com/", "x"}], []},
            {42, []},
            {%{"en" => "https://example.com/"}, invalid: :ignore},
            {%{"en" => "https://example.com/"}, :skip},
            {%{"en" => "https://example.com/"}, %{invalid: :skip}},
            {nil, invalid: :ignore}
          ] do
        assert {:error, %{__exception__: true}} = Hreflang.alternates(alternates, options),
               inspect({alternates, options})

        assert {:error, %{__exception__: true}} = Hreflang.links(alternates, options),
               inspect({alternates, options})
      end
    end

    test "takes a locale or url that is not a string as an invalid entry" do
      for entry <- [
            {%{}, "https://example.com/"},
            {nil, "https://example.com/"},
            {:"", "https://example.com/"},
            {"", "https://example.com/"},
            {42, "https://example.com/"},
            {"en", nil},
            {"en", 42},
            {"en", %{}},
            {"en", ~c"https://example.com/"},
            {"en", String.duplicate("a", 10_000)}
          ] do
        alternates = Map.new([entry])

        assert {:error, %{__exception__: true}} = Hreflang.alternates(alternates),
               inspect(entry)

        ExUnit.CaptureLog.capture_log(fn ->
          send(self(), {:skipped, Hreflang.alternates(alternates, invalid: :skip)})
        end)

        assert_received {:skipped, {:ok, []}}
      end
    end
  end
end
