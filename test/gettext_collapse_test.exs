defmodule Localize.GettextCollapseTest do
  # The Gettext locales "it" and "it_CH" both resolve to "it-CH", the only
  # Italian locale the tests support, so a router on a backend that has both
  # shares one set of `it-CH` routes between them, translated with "it_CH".
  # The fixture catalogues translate "pages" differently for each.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  setup_all do
    suffix = System.unique_integer([:positive])
    backend = Module.concat(__MODULE__, "Gettext#{suffix}")
    router = Module.concat(__MODULE__, "Router#{suffix}")
    links = Module.concat(__MODULE__, "Links#{suffix}")

    Code.compile_string("""
    defmodule #{inspect(backend)} do
      use Gettext.Backend,
        otp_app: :localize_web,
        priv: "test/fixtures/gettext_collapse",
        interpolation: Localize.Gettext.Interpolation
    end
    """)

    warnings =
      capture_io(:stderr, fn ->
        Code.compile_string("""
        defmodule #{inspect(router)} do
          use Phoenix.Router
          use Localize.Routes, gettext: #{inspect(backend)}

          localize do
            get "/pages/:page", PageController, :show
          end
        end
        """)
      end)

    Code.compile_string("""
    defmodule #{inspect(links)} do
      use Localize.VerifiedRoutes,
        router: #{inspect(router)},
        endpoint: MyApp.Endpoint,
        gettext: #{inspect(backend)}

      def path(locale) do
        path_for(locale, "/pages/1")
      end

      def current_path do
        ~q"/pages/1"
      end
    end
    """)

    %{
      backend: backend,
      router: router,
      helpers: Module.concat(router, LocalizedHelpers),
      links: links,
      warnings: warnings
    }
  end

  setup do
    Localize.put_locale(:en)
    :ok
  end

  test "warns once that the Gettext locales share one locale's routes", context do
    %{backend: backend, warnings: warnings} = context

    assert warnings =~
             ~s(Gettext locales ["it", "it_CH"] of #{inspect(backend)} all resolve ) <>
               ~s(to the locale :"it-CH")

    assert warnings =~ ~s(which are translated with "it_CH")
    assert length(String.split(warnings, "all resolve")) == 2
  end

  test "does not warn for a backend whose locales each resolve to their own locale" do
    router = Module.concat(__MODULE__, "Router#{System.unique_integer([:positive])}")

    warnings =
      capture_io(:stderr, fn ->
        Code.compile_string("""
        defmodule #{inspect(router)} do
          use Phoenix.Router
          use Localize.Routes, gettext: MyApp.Gettext, helpers: false
        end
        """)
      end)

    refute warnings =~ "all resolve"
  end

  test "the shared routes are translated with the Gettext locale of the locale", context do
    assert Enum.map(context.router.__routes__(), & &1.path) == ["/pages_it_ch/:page"]
  end

  test "a locale that matches the other Gettext locale links to the shared routes", context do
    %{backend: backend, helpers: helpers, links: links} = context

    for locale_id <- ["it", "it-IT", "it-CH"] do
      {:ok, locale} = Localize.validate_locale(locale_id)
      Localize.put_locale(locale)

      assert helpers.page_path(Plug.Test.conn(:get, "/"), :show, 1) == "/pages_it_ch/1"
      assert links.path(locale) == "/pages_it_ch/1"
      assert links.current_path() == "/pages_it_ch/1"
    end

    {:ok, italian} = Localize.validate_locale("it")
    assert Localize.Locale.gettext_locale_id(italian, backend) == {:ok, "it"}
  end
end
