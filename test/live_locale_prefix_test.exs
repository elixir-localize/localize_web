defmodule Localize.LiveLocalePrefixTest.Sites do
  def url_mode(%Localize.Routes.Request{host: "all.example"}) do
    :prefix_all
  end

  def url_mode(%Localize.Routes.Request{}) do
    :prefix_others
  end

  def published?(%Localize.Routes.Request{}, "/draft", _locale) do
    false
  end

  def published?(%Localize.Routes.Request{}, rest, locale) do
    rest != "/news" or locale.matched_locale_id == :en
  end

  def kept?(%Localize.Routes.Request{path: path}) do
    String.ends_with?(path, "/kept")
  end

  def stored_locale(%Localize.Routes.Request{}, "/legal") do
    "de"
  end

  def stored_locale(%Localize.Routes.Request{}, _path) do
    nil
  end
end

defmodule Localize.LiveLocalePrefixTest.PageLive do
  use Phoenix.LiveView

  def mount(_params, _session, socket) do
    {:ok, socket}
  end

  def handle_params(_params, uri, socket) do
    {:noreply,
     assign(socket,
       uri: uri,
       locale: Localize.get_locale().matched_locale_id,
       gettext: Gettext.get_locale(MyApp.Gettext),
       contact: Localize.Routes.Prefix.localized_path(socket, "/contact"),
       supported: Enum.join(Localize.Live.LocalePrefix.get_settings(socket).supported, " ")
     )}
  end

  def handle_event("patch", %{"to" => to}, socket) do
    {:noreply, push_patch(socket, to: to)}
  end

  def render(assigns) do
    ~H"""
    <p id="locale">{@locale}</p>
    <p id="gettext">{@gettext}</p>
    <p id="contact">{@contact}</p>
    <p id="supported">{@supported}</p>
    <p id="uri">{@uri}</p>
    """
  end
end

defmodule Localize.LiveLocalePrefixTest.AdminPlug do
  @behaviour Plug

  @impl Plug
  def init(options) do
    options
  end

  @impl Plug
  def call(conn, _options) do
    Plug.Conn.send_resp(conn, 200, to_string(Localize.get_locale().matched_locale_id))
  end
end

defmodule Localize.LiveLocalePrefixTest.Router do
  use Phoenix.Router
  import Phoenix.LiveView.Router
  import Localize.Routes, only: [locale_prefix: 1]

  alias Localize.LiveLocalePrefixTest.{AdminPlug, PageLive, Sites}

  pipeline :browser do
    plug(:fetch_session)

    plug(Localize.Plug.PutLocale,
      from: [:path_prefix, :session, :accept_language],
      supported: ["en", "fr", "de"],
      default: "en"
    )
  end

  pipeline :locale_prefix do
    plug(Localize.Plug.LocalePrefix,
      mode: {Sites, :url_mode},
      exists?: {Sites, :published?},
      unprefixed_locale: {Sites, :stored_locale},
      skip?: {Sites, :kept?}
    )
  end

  scope "/admin" do
    pipe_through(:browser)
    get("/", AdminPlug, [])
  end

  scope "/" do
    pipe_through([:browser, :locale_prefix])

    live_session :default,
      on_mount: [{Localize.Live.LocalePrefix, gettext: MyApp.Gettext}],
      session: {Localize.Live.LocalePrefix, :session, []} do
      locale_prefix do
        live("/about", PageLive, :about)
        live("/news", PageLive, :news)
        live("/contact", PageLive, :contact)
        live("/legal", PageLive, :legal)
        live("/draft", PageLive, :draft)
        live("/kept", PageLive, :kept)
      end
    end
  end
end

defmodule Localize.LiveLocalePrefixTest.Endpoint do
  use Phoenix.Endpoint, otp_app: :localize_web

  @session_options [store: :cookie, key: "_live_prefix", signing_salt: "prefix"]

  socket("/live", Phoenix.LiveView.Socket, websocket: [connect_info: [session: @session_options]])
  plug(Plug.Session, @session_options)
  plug(Localize.LiveLocalePrefixTest.Router)
end

defmodule Localize.LiveLocalePrefixTest do
  use ExUnit.Case, async: false

  import Phoenix.ConnTest
  import Phoenix.LiveViewTest
  import ExUnit.CaptureLog

  alias Localize.LiveLocalePrefixTest.Endpoint

  doctest Localize.Live.LocalePrefix

  @endpoint Endpoint

  setup_all do
    Application.put_env(:localize_web, Endpoint,
      secret_key_base: String.duplicate("live-locale-prefix-secret-", 3),
      live_view: [signing_salt: "live_prefix_lv"]
    )

    {:ok, _pid} = Endpoint.start_link()
    :ok
  end

  defp text(html, id) do
    html
    |> LazyHTML.from_fragment()
    |> LazyHTML.query("##{id}")
    |> LazyHTML.text()
  end

  defp prefix_all_conn do
    %{build_conn() | host: "all.example"}
  end

  describe "on mount with :gettext_locale" do
    test ":always sets a locale with no catalogue, :known leaves it alone" do
      session = %{"localize_locale" => "ja"}

      for {mode, expected} <- [{:always, "ja"}, {:known, "en"}] do
        Gettext.put_locale(MyApp.Gettext, "en")

        capture_log(fn ->
          assert {:cont, _socket} =
                   Localize.Live.LocalePrefix.on_mount(
                     [gettext: MyApp.Gettext, gettext_locale: mode],
                     %{},
                     session,
                     struct!(Phoenix.LiveView.Socket)
                   )
        end)

        assert {mode, Gettext.get_locale(MyApp.Gettext)} == {mode, expected}
      end
    end

    test "a :gettext_locale that is not valid is logged and taken as :known" do
      log =
        capture_log(fn ->
          Localize.Live.LocalePrefix.on_mount(
            [gettext: MyApp.Gettext, gettext_locale: :sometimes],
            %{},
            %{"localize_locale" => "fr"},
            struct!(Phoenix.LiveView.Socket)
          )
        end)

      assert log =~ ":gettext_locale"
      assert Gettext.get_locale(MyApp.Gettext) == "fr"
    end
  end

  describe "on mount" do
    test "takes the locale and settings the plugs resolved for the page" do
      {:ok, _view, html} = live(build_conn(), "/fr/about")

      assert text(html, "locale") == "fr"
      assert text(html, "gettext") == "fr"
      assert text(html, "contact") == "/fr/contact"
      assert text(html, "supported") == "en fr de"
    end

    test "serves an unprefixed address in the default locale under :prefix_others" do
      conn = Plug.Test.init_test_session(build_conn(), %{"localize_locale" => "fr"})
      {:ok, _view, html} = live(conn, "/about")

      assert text(html, "locale") == "en"
      assert text(html, "contact") == "/contact"
    end
  end

  describe "on a navigation" do
    test "sets the locale a prefixed address names" do
      {:ok, view, _html} = live(build_conn(), "/fr/about")

      html = render_hook(view, "patch", %{"to" => "/de/about?page=2"})
      assert text(html, "locale") == "de"
      assert text(html, "gettext") == "de"
      assert text(html, "contact") == "/de/contact"
    end

    test "redirects the default locale's prefix under :prefix_others, keeping the query string" do
      {:ok, view, _html} = live(build_conn(), "/fr/about")

      render_hook(view, "patch", %{"to" => "/en/about?page=2"})
      assert_redirect(view, "/about?page=2")
    end

    test "redirects a prefix written another way to the locale's prefix, keeping the query string" do
      {:ok, view, _html} = live(build_conn(), "/fr/about")

      render_hook(view, "patch", %{"to" => "/DE/about?page=2"})
      assert_redirect(view, "/de/about?page=2")
    end

    test "never redirects to an address on another host" do
      {:ok, view, _html} = live(build_conn(), "/fr/about")

      render_hook(view, "patch", %{"to" => "/en//about?page=2"})
      assert_redirect(view, "/about?page=2")
    end

    test "leaves a navigation :skip? says to skip as it is" do
      for {conn_fun, to} <- [{&build_conn/0, "/en/kept"}, {&prefix_all_conn/0, "/kept"}] do
        http = get(Plug.Test.init_test_session(conn_fun.(), %{"localize_locale" => "fr"}), to)
        assert http.status == 200

        {:ok, view, _html} = live(conn_fun.(), "/fr/about")
        html = render_hook(view, "patch", %{"to" => to})
        assert text(html, "locale") == "fr"
        assert text(html, "uri") =~ to
      end
    end

    test "sets the default locale for an unprefixed address under :prefix_others" do
      {:ok, view, _html} = live(build_conn(), "/fr/about")

      html = render_hook(view, "patch", %{"to" => "/about"})
      assert text(html, "locale") == "en"
    end

    test "redirects an unprefixed address to the current locale under :prefix_all" do
      {:ok, view, _html} = live(prefix_all_conn(), "/fr/about")

      render_hook(view, "patch", %{"to" => "/contact"})
      assert_redirect(view, "/fr/contact")
    end

    test "redirects to the default locale when :exists? says the page is not in the current one" do
      {:ok, view, _html} = live(prefix_all_conn(), "/fr/about")

      render_hook(view, "patch", %{"to" => "/news"})
      assert_redirect(view, "/en/news")
    end

    test "serves a page stored with no prefix where it stands, in its locale, under :prefix_all" do
      {:ok, view, _html} = live(prefix_all_conn(), "/fr/about")

      html = render_hook(view, "patch", %{"to" => "/legal?page=2"})
      assert text(html, "locale") == "de"
      assert text(html, "gettext") == "de"
    end

    test "serves a page where it stands when :exists? says it is in neither locale" do
      {:ok, view, _html} = live(prefix_all_conn(), "/fr/about")

      html = render_hook(view, "patch", %{"to" => "/draft"})
      assert text(html, "locale") == "fr"
    end

    test "ends the LiveView for a locale parameter naming no supported locale" do
      Process.flag(:trap_exit, true)
      {:ok, view, _html} = live(build_conn(), "/fr/about")

      capture_log(fn ->
        catch_exit(render_hook(view, "patch", %{"to" => "/blog/about"}))
      end)

      assert_receive {:EXIT, _pid,
                      {%Localize.Plug.LocalePrefix.NotFoundError{locale: "blog"}, _stacktrace}}
    end

    test "does not read a locale query parameter as the route's" do
      {:ok, view, _html} = live(build_conn(), "/fr/about")

      html = render_hook(view, "patch", %{"to" => "/fr/about?locale=blog"})
      assert text(html, "locale") == "fr"
    end
  end

  describe "routes outside the plug's pipeline" do
    test "keep their address under :prefix_all, in the visitor's locale" do
      session = %{"localize_locale" => "fr"}

      admin = get(Plug.Test.init_test_session(prefix_all_conn(), session), "/admin")
      assert {admin.status, admin.resp_body} == {200, "fr"}

      about = get(Plug.Test.init_test_session(prefix_all_conn(), session), "/about")
      assert redirected_to(about, 302) == "/fr/about"
    end
  end

  describe "parity with the plug" do
    test "an HTTP request and a navigation to the same address make the same decision" do
      for {conn_fun, from, to, expected} <- [
            {&build_conn/0, "/fr/about", "/en/about", {:redirect, "/about"}},
            {&build_conn/0, "/fr/about", "/de/about", {:locale, "de"}},
            {&build_conn/0, "/fr/about", "/deu/about", {:redirect, "/de/about"}},
            {&prefix_all_conn/0, "/fr/about", "/DE/about", {:redirect, "/de/about"}},
            {&prefix_all_conn/0, "/fr/about", "/news", {:redirect, "/en/news"}},
            {&prefix_all_conn/0, "/fr/about", "/legal", {:locale, "de"}},
            {&prefix_all_conn/0, "/fr/about", "/draft", {:locale, "fr"}}
          ] do
        http = get(Plug.Test.init_test_session(conn_fun.(), %{"localize_locale" => "fr"}), to)
        {:ok, view, _html} = live(conn_fun.(), from)

        case expected do
          {:redirect, location} ->
            assert redirected_to(http, http.status) == location
            render_hook(view, "patch", %{"to" => to})
            assert_redirect(view, location)

          {:locale, locale} ->
            assert http.status == 200
            assert text(render_hook(view, "patch", %{"to" => to}), "locale") == locale
        end
      end
    end
  end

  describe "session/1" do
    test "hands the LiveView the locale and the resolved settings" do
      conn =
        build_conn()
        |> Map.put(:host, "all.example")
        |> get("/fr/about")

      assert %{
               "localize_locale" => "fr",
               "localize_locale_prefix" => %{
                 "mode" => :prefix_all,
                 "default" => "en",
                 "supported" => ["en", "fr", "de"],
                 "param" => "locale",
                 "exists?" => {Localize.LiveLocalePrefixTest.Sites, :published?},
                 "unprefixed_locale" => {Localize.LiveLocalePrefixTest.Sites, :stored_locale}
               }
             } = Localize.Live.LocalePrefix.session(conn)
    end
  end

  describe "without settings in the session" do
    test "logs and leaves navigations unchecked" do
      socket = struct!(Phoenix.LiveView.Socket)

      log =
        capture_log(fn ->
          assert {:cont, %Phoenix.LiveView.Socket{}} =
                   Localize.Live.LocalePrefix.on_mount(:default, %{}, %{}, socket)
        end)

      assert log =~ "the session holds no settings"
    end
  end
end
