defmodule PathFor.Test do
  use ExUnit.Case

  use Localize.VerifiedRoutes,
    router: MyApp.Router,
    endpoint: MyApp.Endpoint,
    gettext: MyApp.Gettext

  # `path_for/2` and `url_for/2` let the caller force a specific locale at the
  # call site, independent of the process-wide locale set by
  # `Localize.put_locale/1`. Mirrors the macros added to ex_cldr_routes for
  # https://github.com/elixir-cldr/cldr_routes/issues/18.

  describe "path_for/2" do
    test "renders the literal locale's translation regardless of current locale" do
      Localize.put_locale(:en)
      assert path_for(:fr, "/users") == "/users_fr"
      assert path_for(:de, "/users") == "/users_de"
      assert path_for(:en, "/users") == "/users"
    end

    test "does not mutate the process locale" do
      Localize.put_locale(:en)
      _ = path_for(:fr, "/users")
      assert Localize.get_locale().matched_locale_id == :en
    end

    test "supports a runtime locale expression" do
      Localize.put_locale(:en)

      for locale <- [:en, :fr, :de] do
        expected =
          case locale do
            :en -> "/users"
            :fr -> "/users_fr"
            :de -> "/users_de"
          end

        assert path_for(locale, "/users") == expected
      end
    end

    test "supports interpolation in the route string" do
      user_id = 42
      assert path_for(:fr, "/users/#{user_id}") == "/users_fr/42"
    end

    test "supports :locale / :language / :territory interpolation" do
      assert path_for(:de, "/users/:locale") == "/users_de/de"
      assert path_for(:fr, "/users/:territory") == "/users_fr/fr"
    end

    test "accepts a string, a regional variant and a language tag for :fr" do
      {:ok, fr} = Localize.validate_locale("fr")
      {:ok, fr_ch} = Localize.validate_locale("fr-CH")

      assert path_for("fr", "/users") == "/users_fr"
      assert path_for(:"fr-CH", "/users") == "/users_fr"
      assert path_for(fr, "/users") == "/users_fr"
      assert path_for(fr_ch, "/users") == "/users_fr"
    end

    test "renders the default locale's (:en) route for :ja, which has no routes" do
      assert path_for(:ja, "/users/1/faces") == "/users/1/face"
    end

    test "renders the default locale's (:en) route for an invalid locale" do
      for locale <- ["not a locale", "", :"", %{}, 42, String.duplicate("x", 5000)] do
        assert path_for(locale, "/users/1/faces") == "/users/1/face"
        assert url_for(locale, "/users/1/faces") == "http://localhost/users/1/face"
      end
    end

    # The routes' locales reach `route_locale/2` as the language tags the
    # router macros carry; the locale asked for may be anything.
    test "route_locale/2 falls back to the first locale with routes when the default has none" do
      {:ok, fr} = Localize.validate_locale(:fr)
      {:ok, de} = Localize.validate_locale(:de)

      for locale <- [:ja, "not a locale", nil] do
        assert Localize.Routes.route_locale(locale, [fr, de]) == fr
      end
    end

    test "route_locale/2 keeps a locale that has routes" do
      {:ok, fr} = Localize.validate_locale(:fr)
      {:ok, de} = Localize.validate_locale(:de)

      assert Localize.Routes.route_locale(:de, [fr, de]).matched_locale_id == :de
      assert Localize.Routes.route_locale("fr-CH", [fr, de]).matched_locale_id == :fr
    end

    test "renders multiple locales in one template-style pass" do
      Localize.put_locale(:en)

      pairs =
        for locale <- [:en, :fr, :de] do
          {locale, path_for(locale, "/users")}
        end

      assert pairs == [{:en, "/users"}, {:fr, "/users_fr"}, {:de, "/users_de"}]
    end
  end

  describe "url_for/2" do
    test "renders a full URL in the specified locale" do
      Localize.put_locale(:en)
      assert url_for(:fr, "/users") == "http://localhost/users_fr"
      assert url_for(:de, "/users") == "http://localhost/users_de"
      assert url_for(:en, "/users") == "http://localhost/users"
    end

    test "renders the default locale's (:en) URL for :ja, which has no routes" do
      assert url_for(:ja, "/users/1/faces") == "http://localhost/users/1/face"
    end

    test "supports interpolations" do
      assert url_for(:de, "/users/:locale") == "http://localhost/users_de/de"
    end
  end

  describe "hreflang_links/1" do
    test "annotates every configured locale with a fully-qualified url" do
      assert {:ok, safe} = hreflang_links("/users")
      html = Phoenix.HTML.safe_to_string(safe)

      for {locale, path} <- [{"en", "/users"}, {"fr", "/users_fr"}, {"de", "/users_de"}] do
        assert html =~ ~s|hreflang="#{locale}"|
        assert html =~ ~s|href="http://localhost#{path}"|
      end

      assert html =~ ~s|rel="alternate"|
    end

    test "is independent of the process locale" do
      Localize.put_locale(:fr)
      {:ok, from_fr} = hreflang_links("/users")

      Localize.put_locale(:en)
      {:ok, from_en} = hreflang_links("/users")

      assert Phoenix.HTML.safe_to_string(from_fr) == Phoenix.HTML.safe_to_string(from_en)
    end

    test "the set is self-referential, as search engines require" do
      {:ok, safe} = hreflang_links("/users")
      html = Phoenix.HTML.safe_to_string(safe)

      assert length(String.split(html, "rel=\"alternate\"")) - 1 == 4
    end
  end
end
