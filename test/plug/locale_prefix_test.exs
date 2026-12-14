defmodule Localize.Plug.LocalePrefixTest do
  use ExUnit.Case, async: true

  import Plug.Test
  import Plug.Conn
  import ExUnit.CaptureLog

  alias Localize.Plug.{LocalePrefix, PutLocale}

  doctest Localize.Plug.LocalePrefix

  @put_locale [
    from: [:path_prefix, :session, :accept_language],
    supported: ["en", "fr", "de"],
    default: "en"
  ]

  defp request(path, prefix_options, setup \\ []) do
    method = Keyword.get(setup, :method, :get)
    put_locale = Keyword.merge(@put_locale, Keyword.get(setup, :put_locale, []))

    conn =
      method
      |> conn(path)
      |> init_test_session(Keyword.get(setup, :session, %{}))
      |> add_headers(Keyword.get(setup, :headers, []))
      |> Map.merge(Keyword.get(setup, :conn, %{}))
      |> PutLocale.call(PutLocale.init(put_locale))

    LocalePrefix.call(conn, LocalePrefix.init(prefix_options))
  end

  defp add_headers(conn, headers) do
    Enum.reduce(headers, conn, fn {name, value}, conn -> put_req_header(conn, name, value) end)
  end

  defp redirect(conn) do
    {conn.status, get_resp_header(conn, "location"), conn.halted}
  end

  defp served(conn) do
    {conn.halted, PutLocale.get_locale(conn).matched_locale_id, PutLocale.get_locale_source(conn)}
  end

  def url_mode(%Localize.Routes.Request{host: "all.example"}) do
    :prefix_all
  end

  def url_mode(_conn) do
    :prefix_others
  end

  def site_locales(%Localize.Routes.Request{host: "de.example"}, extra) do
    ["de" | extra]
  end

  def site_locales(_conn, extra) do
    ["en", "fr" | extra]
  end

  def published?(
        %Localize.Routes.Request{} = _request,
        rest,
        locale,
        published \\ %{"/about" => [:en, :fr], "/news" => [:en]}
      ) do
    locale.matched_locale_id in Map.get(published, rest, [])
  end

  def rewritten?(%Localize.Routes.Request{assigns: assigns}) do
    Map.get(assigns, :rewritten, false)
  end

  def path_in?(%Localize.Routes.Request{path: path}, paths) do
    if path in paths do
      true
    else
      :no
    end
  end

  def bad_mode(_conn) do
    :prefix_some
  end

  def stored_locale(
        %Localize.Routes.Request{} = _request,
        path,
        stored \\ %{"/no-lang" => "de", "/elsewhere" => "ja"}
      ) do
    Map.get(stored, path)
  end

  describe "under :prefix_others" do
    test "redirects the default locale's prefix with a 301, keeping the query string" do
      assert redirect(request("/en/about", [])) == {301, ["/about"], true}

      assert redirect(request("/en/about?page=2&q=a%20b", [])) ==
               {301, ["/about?page=2&q=a%20b"], true}

      assert redirect(request("/en", [])) == {301, ["/"], true}
      assert redirect(request("/EN/about/", [])) == {301, ["/about"], true}
    end

    test "redirects a prefix written another way to the locale's prefix with a 301, keeping the query string" do
      assert redirect(request("/FR/about", [])) == {301, ["/fr/about"], true}
      assert redirect(request("/fra/about?page=2", [])) == {301, ["/fr/about?page=2"], true}
      assert redirect(request("/Fr", [])) == {301, ["/fr"], true}

      assert redirect(request("/fra/about", mode: :prefix_all)) == {301, ["/fr/about"], true}
      assert redirect(request("/ENG/about", mode: :prefix_all)) == {301, ["/en/about"], true}

      conn = request("/FR/about", [], conn: %{script_name: ["app"]})
      assert redirect(conn) == {301, ["/app/fr/about"], true}

      conn = request("/FR/about", [], method: :post)
      assert served(conn) == {false, :fr, :path_prefix}
    end

    test "never redirects to an address on another host" do
      assert redirect(request("/en/\\evil.com", [])) == {301, ["/evil.com"], true}
      assert redirect(request("/EN/\\evil.com", [])) == {301, ["/evil.com"], true}
      assert redirect(request("/en//evil.com?q=1", [])) == {301, ["/evil.com?q=1"], true}
      assert redirect(request("/en/%5Cevil.com", [])) == {301, ["/%5Cevil.com"], true}
      assert redirect(request("/\\evil.com", mode: :prefix_all)) == {302, ["/en/evil.com"], true}
    end

    test "serves a prefixed address in the locale it names" do
      assert served(request("/fr/about", [])) == {false, :fr, :path_prefix}

      assert served(request("/de", [], session: %{"localize_locale" => "fr"})) ==
               {false, :de, :path_prefix}
    end

    test "serves an address with no prefix in the default locale, whatever the visitor's" do
      for setup <- [
            [],
            [session: %{"localize_locale" => "fr"}],
            [headers: [{"accept-language", "de"}]]
          ] do
        assert served(request("/about", [], setup)) == {false, :en, :default}, inspect(setup)
      end
    end

    test "sets the replaced locale for Localize, Gettext and content-language" do
      conn =
        request("/about", [],
          session: %{"localize_locale" => "fr"},
          put_locale: [gettext: MyApp.Gettext, content_language: true]
        )

      assert Localize.get_locale().matched_locale_id == :en
      assert Gettext.get_locale(MyApp.Gettext) == "en"
      assert get_resp_header(conn, "content-language") == ["en"]
    end
  end

  describe "under :prefix_all" do
    test "redirects an address with no prefix to the visitor's locale with a 302" do
      assert redirect(
               request("/about", [mode: :prefix_all], session: %{"localize_locale" => "fr"})
             ) ==
               {302, ["/fr/about"], true}

      assert redirect(
               request("/about?page=2", [mode: :prefix_all], headers: [{"accept-language", "de"}])
             ) == {302, ["/de/about?page=2"], true}

      assert redirect(request("/", [mode: :prefix_all], headers: [{"accept-language", "fr"}])) ==
               {302, ["/fr"], true}
    end

    test "redirects a visitor with no locale to the default locale" do
      assert redirect(request("/about", mode: :prefix_all)) == {302, ["/en/about"], true}
    end

    test "carries the vary of the sources read on a 302" do
      conn = request("/about", [mode: :prefix_all], headers: [{"accept-language", "fr"}])

      assert conn.status == 302
      assert get_resp_header(conn, "vary") == ["cookie, accept-language"]
    end

    test "serves a prefixed address in the locale it names, the default's included" do
      assert served(request("/en/about", mode: :prefix_all)) == {false, :en, :path_prefix}
      assert served(request("/fr/about", mode: :prefix_all)) == {false, :fr, :path_prefix}
    end

    test "redirects to the default locale when :exists? says the page is not in the visitor's" do
      for exists <- [
            {__MODULE__, :published?},
            {__MODULE__, :published?, [%{"/about" => [:en, :fr], "/news" => [:en]}]}
          ] do
        options = [mode: :prefix_all, exists?: exists]
        french = [headers: [{"accept-language", "fr"}]]
        german = [headers: [{"accept-language", "de"}]]

        assert redirect(request("/about", options, french)) == {302, ["/fr/about"], true}
        assert redirect(request("/about", options, german)) == {302, ["/en/about"], true}
        assert redirect(request("/news", options, french)) == {302, ["/en/news"], true}
      end
    end

    test "serves a page where it stands when :exists? says it is in neither the visitor's locale nor the default" do
      options = [mode: :prefix_all, exists?: {__MODULE__, :published?}]

      assert served(request("/draft", options, headers: [{"accept-language", "fr"}])) ==
               {false, :fr, :accept_language}

      assert served(request("/draft", options)) == {false, :en, :default}
    end
  end

  describe "under :prefix_all with :unprefixed_locale" do
    test "serves a page stored with no prefix where it stands, in its locale" do
      for unprefixed <- [
            {__MODULE__, :stored_locale},
            {__MODULE__, :stored_locale, [%{"/no-lang" => "de"}]}
          ] do
        options = [mode: :prefix_all, unprefixed_locale: unprefixed]
        french = [headers: [{"accept-language", "fr"}]]

        assert served(request("/no-lang?page=2", options, french)) == {false, :de, :default}
        assert redirect(request("/about", options, french)) == {302, ["/fr/about"], true}
      end
    end

    test "redirects a path whose stored locale is not supported" do
      options = [mode: :prefix_all, unprefixed_locale: {__MODULE__, :stored_locale}]

      assert redirect(request("/elsewhere", options, headers: [{"accept-language", "fr"}])) ==
               {302, ["/fr/elsewhere"], true}
    end

    test "is not consulted under :prefix_others" do
      options = [unprefixed_locale: {__MODULE__, :stored_locale}]
      assert served(request("/no-lang", options)) == {false, :en, :default}
    end
  end

  describe "requests" do
    test "redirects only GET and HEAD" do
      assert redirect(request("/en/about", [], method: :head)) == {301, ["/about"], true}

      for method <- [:post, :put, :patch, :delete] do
        conn = request("/en/about", [], method: method)
        assert {conn.halted, conn.status} == {false, nil}, inspect(method)
      end

      conn =
        request("/about", [mode: :prefix_all],
          method: :post,
          session: %{"localize_locale" => "fr"}
        )

      assert served(conn) == {false, :fr, :session}
    end

    test "keeps the script name of a mounted application in the location" do
      conn = request("/en/about", [], conn: %{script_name: ["app"]})
      assert redirect(conn) == {301, ["/app/about"], true}
    end

    test "answers a locale parameter naming no supported locale with a 404" do
      exception =
        assert_raise LocalePrefix.NotFoundError, fn ->
          request("/blog/about", [], conn: %{path_params: %{"locale" => "blog"}})
        end

      assert Plug.Exception.status(exception) == 404
      assert Exception.message(exception) =~ ~s|"blog" is not a supported locale|

      for value <- ["fr-ca", "frx", ""] do
        assert_raise LocalePrefix.NotFoundError, fn ->
          request("/x/about", [], conn: %{path_params: %{"locale" => value}})
        end
      end
    end

    test "passes a locale parameter written as a supported locale's prefix, and redirects one written another way" do
      for value <- ["fr", "de"] do
        conn = request("/#{value}/about", [], conn: %{path_params: %{"locale" => value}})
        assert {conn.halted, conn.status} == {false, nil}
      end

      for value <- ["FR", "fra"] do
        conn = request("/#{value}/about", [], conn: %{path_params: %{"locale" => value}})
        assert redirect(conn) == {301, ["/fr/about"], true}
      end

      assert redirect(request("/en/about", [], conn: %{path_params: %{"locale" => "en"}})) ==
               {301, ["/about"], true}
    end

    test "leaves a request :skip? says to skip as it is, and puts its settings on the conn" do
      skip = [skip?: {__MODULE__, :rewritten?}]

      for {path, locale} <- [{"/en/about", :en}, {"/FR/about", :fr}, {"/en/\\evil.com", :en}] do
        conn = request(path, skip, conn: %{assigns: %{rewritten: true}})
        assert served(conn) == {false, locale, :path_prefix}
        assert LocalePrefix.get_settings(conn).skip? == {__MODULE__, :rewritten?}
      end

      conn = request("/about", [mode: :prefix_all] ++ skip, conn: %{assigns: %{rewritten: true}})
      assert {conn.halted, conn.status} == {false, nil}

      conn =
        request("/blog/about", skip,
          conn: %{assigns: %{rewritten: true}, path_params: %{"locale" => "blog"}}
        )

      assert {conn.halted, conn.status} == {false, nil}

      assert redirect(request("/en/about", skip)) == {301, ["/about"], true}
    end

    test "takes anything :skip? returns but true as false" do
      skip = [skip?: {__MODULE__, :path_in?, [["/en/about"]]}]

      assert served(request("/en/about", skip)) == {false, :en, :path_prefix}
      assert redirect(request("/en/news", skip)) == {301, ["/news"], true}
    end

    test "reads the parameter named by :param, or by PutLocale's :param" do
      assert_raise LocalePrefix.NotFoundError, fn ->
        request("/blog/about", [param: "lang"], conn: %{path_params: %{"lang" => "blog"}})
      end

      assert_raise LocalePrefix.NotFoundError, fn ->
        request("/blog/about", [],
          conn: %{path_params: %{"lang" => "blog"}},
          put_locale: [param: "lang"]
        )
      end

      conn = request("/blog/about", [], conn: %{path_params: %{"lang" => "blog"}})
      assert served(conn) == {false, :en, :default}
    end
  end

  describe "settings" do
    test "takes PutLocale's supported locales and default by default" do
      conn = request("/fr/about", [], put_locale: [supported: ["de", "fr"], default: "de"])
      {:ok, german} = Localize.validate_locale("de")

      assert LocalePrefix.get_settings(conn) == %{
               mode: :prefix_others,
               default: german,
               supported: ["de", "fr"],
               param: "locale",
               exists?: nil,
               unprefixed_locale: nil,
               skip?: nil
             }

      assert redirect(
               request("/de/about", [], put_locale: [supported: ["de", "fr"], default: "de"])
             ) ==
               {301, ["/about"], true}
    end

    test "takes the mode, supported locales and default from functions of the request" do
      options = [
        mode: {__MODULE__, :url_mode},
        supported: {__MODULE__, :site_locales, [[]]},
        default: "en"
      ]

      assert redirect(request("/about", options, conn: %{host: "all.example"})) ==
               {302, ["/en/about"], true}

      assert redirect(request("/en/about", options, conn: %{host: "other.example"})) ==
               {301, ["/about"], true}
    end

    test "logs and passes on a request when an option resolves to a value it cannot use" do
      for options <- [
            [mode: {__MODULE__, :bad_mode}],
            [default: "pt"],
            [supported: {__MODULE__, :bad_mode}]
          ] do
        log =
          capture_log(fn ->
            conn = request("/en/about", options)
            send(self(), {:conn, conn})
          end)

        assert_received {:conn, conn}
        assert {conn.halted, conn.status} == {false, nil}, inspect(options)
        assert log =~ "Localize.Plug.LocalePrefix", inspect(options)
      end
    end

    test "logs and passes on a request PutLocale has not run on" do
      log =
        capture_log(fn ->
          conn = LocalePrefix.call(conn(:get, "/en/about"), LocalePrefix.init([]))
          send(self(), {:conn, conn})
        end)

      assert_received {:conn, %Plug.Conn{halted: false, status: nil}}
      assert log =~ "Localize.Plug.PutLocale, which has not run"
    end

    test "refuses options it cannot use when the plug is initialised" do
      for options <- [
            %{},
            [mode: :prefix_some],
            [supported: "fr"],
            [exists?: fn _conn, _rest, _locale -> true end],
            [unprefixed_locale: fn _conn, _path -> "fr" end],
            [unprefixed_locale: "fr"],
            [skip?: true],
            [skip?: fn _request -> true end],
            [param: ""],
            [default: 42],
            [prefix: "x"]
          ] do
        assert_raise ArgumentError, ~r/Localize.Plug.LocalePrefix/, fn ->
          LocalePrefix.init(options)
        end
      end
    end
  end
end
