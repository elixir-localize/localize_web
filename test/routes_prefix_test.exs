defmodule Localize.Routes.PrefixTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog

  alias Localize.Routes.Prefix

  doctest Localize.Routes.Prefix
  doctest Localize.Routes.Request

  @supported ["en", "fr", :"zh-Hant"]

  defp locale_id({:ok, {nil, rest}}) do
    {nil, rest}
  end

  defp locale_id({:ok, {locale, rest}}) do
    {locale.matched_locale_id, rest}
  end

  describe "split/2" do
    test "reads a first segment that names a supported locale, in any case and either separator" do
      for {path, expected} <- [
            {"/fr/about", {:fr, "/about"}},
            {"/FR", {:fr, "/"}},
            {"/fr/", {:fr, "/"}},
            {"/fr?page=2", {:fr, "/?page=2"}},
            {"/fr#top", {:fr, "/#top"}},
            {"/fr/a/b?c=d#e", {:fr, "/a/b?c=d#e"}},
            {"/zh-hant/blog", {:"zh-Hant", "/blog"}},
            {"/ZH_HANT", {:"zh-Hant", "/"}}
          ] do
        assert {path, locale_id(Prefix.split(path, @supported))} == {path, expected}
      end
    end

    test "reads no locale from a segment that only resembles a supported one" do
      for path <- [
            "/",
            "/about",
            "/fr-ca/about",
            "/frx",
            "/fr-latn/about",
            "/de/about",
            "/blog/fr",
            "/?fr",
            "/#fr"
          ] do
        assert Prefix.split(path, @supported) == {:ok, {nil, path}}
      end
    end

    test "reads a segment whose validated tag is a supported locale's, such as an alias" do
      for {path, expected} <- [
            {"/fra/about", {:fr, "/about"}},
            {"/fre", {:fr, "/"}},
            {"/deu/x", {:de, "/x"}}
          ] do
        assert {path, locale_id(Prefix.split(path, ["en", "fr", "de"]))} == {path, expected}
      end
    end

    test "matches supported entries as validated tags, skipping one that names no locale" do
      {:ok, french} = Localize.validate_locale("fr")

      assert locale_id(Prefix.split("/fr/x", [:en, french])) == {:fr, "/x"}
      assert locale_id(Prefix.split("/zh-hant/x", ["zh_Hant"])) == {:"zh-Hant", "/x"}
      assert Prefix.split("/blog/x", ["en", "blog", 42]) == {:ok, {nil, "/blog/x"}}
    end

    test "takes the locales configured for Localize by default" do
      assert locale_id(Prefix.split("/it-ch/x")) == {:"it-CH", "/x"}
      assert locale_id(Prefix.split("/pt/x")) == {nil, "/pt/x"}
    end

    test "takes atoms, strings and language tags in the supported list, and ignores other entries" do
      {:ok, french} = Localize.validate_locale("fr")

      assert locale_id(Prefix.split("/fr/x", [french])) == {:fr, "/x"}
      assert locale_id(Prefix.split("/fr/x", [nil, 42, %{}, :fr])) == {:fr, "/x"}
      assert Prefix.split("/fr/x", []) == {:ok, {nil, "/fr/x"}}
    end

    test "returns an error, never raises, for a path or list it cannot use" do
      for {path, supported} <- [
            {nil, nil},
            {"", nil},
            {"fr/about", nil},
            {~c"/fr", nil},
            {"/fr", %{}},
            {"/fr", "fr"}
          ] do
        assert {:error, %{__exception__: true}} = Prefix.split(path, supported),
               inspect({path, supported})
      end
    end
  end

  describe "path/3" do
    defp path(path, locale, options \\ []) do
      Prefix.path(path, locale, Keyword.merge([default: :en, supported: @supported], options))
    end

    test "under :prefix_others gives the default locale no prefix and the others one" do
      for {from, locale, expected} <- [
            {"/about", :en, "/about"},
            {"/about", :fr, "/fr/about"},
            {"/fr/about", :en, "/about"},
            {"/fr/about", :fr, "/fr/about"},
            {"/fr/about", "zh-Hant", "/zh-hant/about"},
            {"/zh-hant/about", :fr, "/fr/about"},
            {"/en/about", :en, "/about"}
          ] do
        assert {from, locale, path(from, locale)} == {from, locale, {:ok, expected}}
      end
    end

    test "under :prefix_all gives every locale a prefix" do
      for {from, locale, expected} <- [
            {"/about", :en, "/en/about"},
            {"/about", :fr, "/fr/about"},
            {"/fr/about", :en, "/en/about"},
            {"/en/about", :en, "/en/about"}
          ] do
        assert {from, locale, path(from, locale, mode: :prefix_all)} ==
                 {from, locale, {:ok, expected}}
      end
    end

    test "writes the root of a site without a trailing slash, and keeps a query string" do
      assert path("/", :fr) == {:ok, "/fr"}
      assert path("/fr", :en) == {:ok, "/"}
      assert path("/?q=1", :fr) == {:ok, "/fr?q=1"}
      assert path("/fr?q=1#a", :en) == {:ok, "/?q=1#a"}
      assert path("/fr/x?q=1", :en, mode: :prefix_all) == {:ok, "/en/x?q=1"}
    end

    test "matches the locale against the supported ones, as the plugs do" do
      assert path("/about", "fr-CA") == {:ok, "/fr/about"}
      assert path("/about", "zh_Hant") == {:ok, "/zh-hant/about"}

      {:ok, french} = Localize.validate_locale("fr")
      assert path("/about", french) == {:ok, "/fr/about"}
    end

    test "matches the default locale against the supported ones" do
      assert path("/fr/about", "fr-CA", default: "fr-CA") == {:ok, "/about"}
    end

    test "compares the default locale with the locale as validated tags" do
      assert path("/fr/about", "eng", default: :en) == {:ok, "/about"}
      assert path("/fr/about", :en, default: "EN") == {:ok, "/about"}
    end

    test "writes a prefix as the canonical tag of the supported locale, in lower case" do
      assert Prefix.path("/about", "zh-Hant", supported: ["en", "zh_Hant"]) ==
               {:ok, "/zh-hant/about"}
    end

    test "never returns a path that a browser reads as another host" do
      assert path("/en//evil.com", :en) == {:ok, "/evil.com"}
      assert path("/fr/\\evil.com", :en) == {:ok, "/evil.com"}
      assert path("//evil.com", :en) == {:ok, "/evil.com"}
      assert path("/\\evil.com", :fr) == {:ok, "/fr/evil.com"}
    end

    test "takes the default locale and the configured locales by default" do
      assert Prefix.path("/about", :fr) == {:ok, "/fr/about"}
      assert Prefix.path("/fr/about", :en) == {:ok, "/about"}
    end

    test "returns an error, never raises, for a path, locale or option it cannot use" do
      for {from, locale, options} <- [
            {"about", :fr, []},
            {nil, :fr, []},
            {"/about", :de, []},
            {"/about", nil, []},
            {"/about", 42, []},
            {"/about", "not a locale!", []},
            {"/about", :fr, [mode: :prefix_some]},
            {"/about", :fr, [default: :de]},
            {"/about", :fr, [supported: "fr"]},
            {"/about", :fr, [supported: []]}
          ] do
        assert {:error, %{__exception__: true}} = path(from, locale, options),
               inspect({from, locale, options})
      end

      assert {:error, %{__exception__: true}} = Prefix.path("/about", :fr, %{})
    end
  end

  describe "target/3" do
    defp target(path, locale, options \\ []) do
      result =
        Prefix.target(path, locale, Keyword.merge([default: :en, supported: @supported], options))

      case result do
        {:serve, locale} -> {:serve, locale.matched_locale_id}
        other -> other
      end
    end

    def published?(rest, locale, published \\ %{"/about" => [:en, :fr], "/news" => [:en]}) do
      locale.matched_locale_id in Map.get(published, rest, [])
    end

    test "under :prefix_others serves a path by its prefix, and redirects the default prefix with a 301" do
      for visitor <- [:en, :fr, "zh-Hant", nil] do
        assert target("/about", visitor) == {:serve, :en}
        assert target("/fr/about", visitor) == {:serve, :fr}
        assert target("/zh-hant/about", visitor) == {:serve, :"zh-Hant"}
        assert target("/en/about", visitor) == {:redirect, "/about", 301}
        assert target("/EN", visitor) == {:redirect, "/", 301}
        assert target("/blog/fr", visitor) == {:serve, :en}
      end
    end

    test "redirects a prefix written another way to the locale's prefix with a 301, under either mode" do
      for mode <- [:prefix_others, :prefix_all], visitor <- [:en, :fr, nil] do
        options = [mode: mode]

        assert target("/FR/about", visitor, options) == {:redirect, "/fr/about", 301}
        assert target("/fra/about", visitor, options) == {:redirect, "/fr/about", 301}
        assert target("/Fr", visitor, options) == {:redirect, "/fr", 301}
        assert target("/zh_hant/about", visitor, options) == {:redirect, "/zh-hant/about", 301}
        assert target("/zh-Hant/about", visitor, options) == {:redirect, "/zh-hant/about", 301}

        assert target("/FR/about?page=2#top", visitor, options) ==
                 {:redirect, "/fr/about?page=2#top", 301}

        assert target("/fr?page=2", visitor, options) == {:serve, :fr}
      end

      assert target("/ENG/about", :fr, mode: :prefix_all) == {:redirect, "/en/about", 301}
      assert target("/ENG/about", :fr) == {:redirect, "/about", 301}
    end

    test "under :prefix_all serves a prefixed path, and redirects an unprefixed one to the visitor's locale with a 302" do
      prefix_all = [mode: :prefix_all]

      assert target("/en/about", :fr, prefix_all) == {:serve, :en}
      assert target("/fr/about", :en, prefix_all) == {:serve, :fr}
      assert target("/about", :fr, prefix_all) == {:redirect, "/fr/about", 302}
      assert target("/about", :en, prefix_all) == {:redirect, "/en/about", 302}
      assert target("/about", "fr-CA", prefix_all) == {:redirect, "/fr/about", 302}
      assert target("/", "zh-Hant", prefix_all) == {:redirect, "/zh-hant", 302}
    end

    test "under :prefix_all redirects a visitor with no supported locale to the default locale" do
      for visitor <- [nil, :de, "not a locale!", 42] do
        assert target("/about", visitor, mode: :prefix_all) == {:redirect, "/en/about", 302}
      end
    end

    test "keeps the query string and fragment on a redirect" do
      assert target("/en/about?page=2#top", :fr) == {:redirect, "/about?page=2#top", 301}
      assert target("/en?page=2", :fr) == {:redirect, "/?page=2", 301}

      assert target("/about?page=2", :fr, mode: :prefix_all) ==
               {:redirect, "/fr/about?page=2", 302}

      assert target("/?page=2", :fr, mode: :prefix_all) == {:redirect, "/fr?page=2", 302}
    end

    test "never redirects to an address on another host" do
      paths = [
        "/en//evil.com",
        "/EN//evil.com",
        "/en/\\evil.com",
        "/en//\\evil.com",
        "/en/\t/evil.com",
        "/en/\n\\evil.com",
        "//evil.com",
        "/\\evil.com",
        "/FR//evil.com"
      ]

      locations =
        for mode <- [:prefix_others, :prefix_all],
            visitor <- [:en, :fr, nil],
            path <- paths,
            {:redirect, location, _status} <- [target(path, visitor, mode: mode)] do
          {path, location}
        end

      assert match?([_ | _], locations)

      for {path, location} <- locations do
        refute location =~ ~r"^/[/\\\t\n\r]", "#{inspect(path)} gave #{inspect(location)}"
      end

      assert target("/en//evil.com/x?q=1", :fr) == {:redirect, "/evil.com/x?q=1", 301}
      assert target("/en/\\evil.com", :fr) == {:redirect, "/evil.com", 301}
      assert target("/FR//evil.com", :fr) == {:redirect, "/fr/evil.com", 301}
      assert target("//evil.com", :fr, mode: :prefix_all) == {:redirect, "/fr/evil.com", 302}
      assert target("/en/%2F%2Fevil.com", :fr) == {:redirect, "/%2F%2Fevil.com", 301}
      assert target("/en?next=//evil.com", :fr) == {:redirect, "/?next=//evil.com", 301}
    end

    test "redirects to the default locale when :exists? says the page is not in the visitor's" do
      for exists <- [
            &published?/2,
            {__MODULE__, :published?},
            {__MODULE__, :published?, [%{"/about" => [:en, :fr], "/news" => [:en]}]}
          ] do
        options = [mode: :prefix_all, exists?: exists]

        assert target("/about", :fr, options) == {:redirect, "/fr/about", 302}
        assert target("/about", "zh-Hant", options) == {:redirect, "/en/about", 302}
        assert target("/news", :fr, options) == {:redirect, "/en/news", 302}
      end
    end

    test "serves a page where it stands when :exists? says it is in neither the visitor's locale nor the default" do
      options = [mode: :prefix_all, exists?: &published?/2]

      assert target("/draft", :fr, options) == {:serve, :fr}
      assert target("/draft?page=2", :fr, options) == {:serve, :fr}
      assert target("/draft", "zh-Hant", options) == {:serve, :"zh-Hant"}
      assert target("/draft", :ja, options) == {:serve, :en}
      assert target("/draft", nil, options) == {:serve, :en}
    end

    test "asks :exists? of the visitor's locale, then the default locale, once each" do
      test_pid = self()

      exists = fn rest, locale ->
        send(test_pid, {:asked, rest, locale.matched_locale_id})
        false
      end

      target("/draft?page=2#top", :fr, mode: :prefix_all, exists?: exists)
      assert_received {:asked, "/draft", :fr}
      assert_received {:asked, "/draft", :en}

      target("/draft", :en, mode: :prefix_all, exists?: exists)
      assert_received {:asked, "/draft", :en}
      refute_received {:asked, _rest, _locale}
    end

    test "takes anything :exists? returns but true as false" do
      for answer <- [false, nil, :yes, "true", {:ok, true}] do
        options = [mode: :prefix_all, exists?: fn _rest, _locale -> answer end]
        assert target("/about", :fr, options) == {:serve, :fr}
      end
    end

    test "consults :exists? only for a redirect under :prefix_all" do
      refuse = fn _rest, _locale -> flunk("called") end

      assert target("/fr/about", :fr, exists?: refuse) == {:serve, :fr}
      assert target("/about", :fr, exists?: refuse) == {:serve, :en}
      assert target("/fr/about", :fr, mode: :prefix_all, exists?: refuse) == {:serve, :fr}
    end

    def stored_locale(rest, stored \\ %{"/no-lang" => "zh_Hant", "/old" => "fr-CA"}) do
      Map.get(stored, rest)
    end

    test "serves a page stored with no prefix where it stands, in its locale, under :prefix_all" do
      for unprefixed <- [
            &stored_locale/1,
            {__MODULE__, :stored_locale},
            {__MODULE__, :stored_locale, [%{"/no-lang" => "zh_Hant", "/old" => "fr-CA"}]}
          ] do
        options = [mode: :prefix_all, unprefixed_locale: unprefixed]

        assert target("/no-lang", :fr, options) == {:serve, :"zh-Hant"}
        assert target("/no-lang?page=2", :fr, options) == {:serve, :"zh-Hant"}
        assert target("/no-lang#top", :fr, options) == {:serve, :"zh-Hant"}
        assert target("/old", :en, options) == {:serve, :fr}
        assert target("/about", :fr, options) == {:redirect, "/fr/about", 302}
      end
    end

    test "redirects a path :unprefixed_locale gives no supported locale for" do
      for answer <- [nil, false, true, "ja", "blog", :"", 42] do
        options = [mode: :prefix_all, unprefixed_locale: fn _rest -> answer end]
        assert target("/about", :fr, options) == {:redirect, "/fr/about", 302}, inspect(answer)
      end
    end

    test "consults :unprefixed_locale only for a path with no prefix under :prefix_all" do
      refuse = fn _rest -> flunk("called") end

      assert target("/about", :fr, unprefixed_locale: refuse) == {:serve, :en}
      assert target("/fr/about", :fr, unprefixed_locale: refuse) == {:serve, :fr}

      assert target("/fr/about", :en, mode: :prefix_all, unprefixed_locale: refuse) ==
               {:serve, :fr}
    end

    test "matches the default locale against the supported ones" do
      assert target("/fr/about", :en, default: "fr-CA") == {:redirect, "/about", 301}
      assert target("/about", :en, default: "fr-CA") == {:serve, :fr}
    end

    test "returns an error, never raises, for a path or option it cannot use" do
      for {path, options} <- [
            {"about", []},
            {nil, []},
            {"/about", [mode: :prefix_some]},
            {"/about", [default: :de]},
            {"/about", [default: nil]},
            {"/about", [supported: "fr"]},
            {"/about", [exists?: fn _rest -> true end]},
            {"/about", [exists?: "published"]},
            {"/about", [exists?: {"Pages", :published?}]},
            {"/about", [unprefixed_locale: fn _rest, _other -> "fr" end]},
            {"/about", [unprefixed_locale: "fr"]}
          ] do
        assert {:error, %{__exception__: true}} = target(path, :fr, options),
               inspect({path, options})
      end

      assert {:error, %{__exception__: true}} = Prefix.target("/about", :fr, %{})
    end
  end

  describe "localized_path/3" do
    @settings %{mode: :prefix_others, default: "en", supported: ["en", "fr", "de"]}

    defp prefixed_conn(path, setup \\ []) do
      :get
      |> Plug.Test.conn(path)
      |> Map.merge(Keyword.get(setup, :conn, %{}))
      |> Plug.Test.init_test_session(%{})
      |> Localize.Plug.PutLocale.call(
        Localize.Plug.PutLocale.init(
          from: [:path_prefix],
          supported: ["en", "fr", "de"],
          default: "en"
        )
      )
      |> Localize.Plug.LocalePrefix.call(
        Localize.Plug.LocalePrefix.init(Keyword.get(setup, :prefix, []))
      )
    end

    defp logged(function) do
      log = capture_log(fn -> send(self(), {:result, function.()}) end)
      assert_received {:result, result}
      {result, log}
    end

    test "gives the address in the current locale, or the one given, by a map of settings" do
      {:ok, _locale} = Localize.put_locale(:fr)

      assert Prefix.localized_path(@settings, "/about") == "/fr/about"
      assert Prefix.localized_path(@settings, "/about", :en) == "/about"

      assert Prefix.localized_path(@settings, "/de/about?page=2#top", "fr-CA") ==
               "/fr/about?page=2#top"

      assert Prefix.localized_path(%{@settings | mode: :prefix_all}, "/about", :en) == "/en/about"
    end

    test "takes the settings and the locale of a request LocalePrefix has run on" do
      conn = prefixed_conn("/fr/contact")
      {:ok, _locale} = Localize.put_locale(:de)

      assert Prefix.localized_path(conn, "/about") == "/fr/about"
      assert Prefix.localized_path(conn, "/fr/about", :en) == "/about"

      conn = prefixed_conn("/de/contact", prefix: [mode: :prefix_all])
      assert Prefix.localized_path(conn, "/about", :en) == "/en/about"
    end

    test "keeps the script name of a mounted application in front of the prefix" do
      conn = prefixed_conn("/fr/contact", conn: %{script_name: ["app"]})

      assert Prefix.localized_path(conn, "/app/about") == "/app/fr/about"
      assert Prefix.localized_path(conn, "/app") == "/app/fr"
      assert Prefix.localized_path(conn, "/app?page=2") == "/app/fr?page=2"
      assert Prefix.localized_path(conn, "/app/fr/about", :en) == "/app/about"
      assert Prefix.localized_path(conn, "/apple") == "/fr/apple"
      assert Prefix.localized_path(conn, "/about") == "/fr/about"
    end

    test "takes the settings a live hook put on a socket" do
      socket = struct!(Phoenix.LiveView.Socket, private: %{localize_locale_prefix: @settings})

      assert Prefix.localized_path(socket, "/about", :de) == "/de/about"
    end

    test "logs and returns the path as it is when it cannot localize it" do
      for {source, path, locale} <- [
            {Plug.Test.conn(:get, "/about"), "/about", :fr},
            {struct!(Phoenix.LiveView.Socket), "/about", :fr},
            {@settings, "/about", :pt},
            {@settings, "about", :fr},
            {%{@settings | mode: :prefix_some}, "/about", :fr},
            {42, "/about", :fr},
            {URI.parse(""), "/about", :fr}
          ] do
        {result, log} = logged(fn -> Prefix.localized_path(source, path, locale) end)

        assert result == path, inspect({source, path, locale})
        assert log =~ "Localize.Routes.Prefix.localized_path/3"
      end
    end

    test "logs and returns an empty string for a path that is not a string" do
      for path <- [nil, 42, ~c"/about"] do
        assert {"", log} = logged(fn -> Prefix.localized_path(@settings, path) end)
        assert log =~ "is not a path"
      end
    end
  end
end
