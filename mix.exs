defmodule LocalizeWeb.MixProject do
  use Mix.Project

  @version "1.7.0"

  def project do
    [
      app: :localize_web,
      version: @version,
      elixir: "~> 1.17",
      name: "Localize Web",
      description: description(),
      source_url: "https://github.com/elixir-localize/localize_web",
      package: package(),
      docs: docs(),
      start_permanent: Mix.env() == :prod,
      elixirc_paths: elixirc_paths(Mix.env()),
      aliases: aliases(),
      deps: deps(),
      test_coverage: [ignore_modules: coverage_ignore_modules()],
      dialyzer: [
        plt_add_apps: ~w(gettext phoenix phoenix_live_view phoenix_html)a,
        flags: [
          :error_handling,
          :unknown,
          :underspecs,
          :extra_return,
          :missing_return
        ]
      ]
    ]
  end

  defp description do
    """
    Plugs, localized routes, and HTML helpers for the Localize library.
    """
  end

  defp package do
    [
      licenses: ["Apache-2.0"],
      links: links(),
      files: ~w(lib guides mix.exs README.md usage-rules.md LICENSE* CHANGELOG.md)
    ]
  end

  def links do
    %{
      "GitHub" => "https://github.com/elixir-localize/localize_web",
      "Readme" => "https://github.com/elixir-localize/localize_web/blob/v#{@version}/README.md",
      "Changelog" =>
        "https://github.com/elixir-localize/localize_web/blob/v#{@version}/CHANGELOG.md"
    }
  end

  defp docs do
    [
      main: "readme",
      formatters: ["html", "markdown"],
      extras: [
        "README.md",
        "usage-rules.md",
        "CHANGELOG.md",
        "guides/http-locale-discovery.md",
        "guides/phoenix-localized-routing.md",
        "guides/runtime-locale-routing.md",
        "guides/localized-html-helpers.md",
        "guides/mf2-messages-in-heex.md"
      ],
      groups_for_extras: [
        Guides: [
          "guides/http-locale-discovery.md",
          "guides/phoenix-localized-routing.md",
          "guides/runtime-locale-routing.md",
          "guides/localized-html-helpers.md",
          "guides/mf2-messages-in-heex.md"
        ]
      ],
      groups_for_modules: [
        Plugs: [
          Localize.Plug,
          Localize.Plug.NoSessionLocaleError,
          Localize.Plug.PutLocale,
          Localize.Plug.PutSession,
          Localize.Plug.LocalePrefix,
          Localize.Plug.LocalePrefix.NotFoundError,
          Localize.Live.LocalePrefix,
          Localize.Plug.AcceptLanguage,
          Localize.AcceptLanguage
        ],
        Routes: [
          Localize.Routes,
          Localize.Routes.Prefix,
          Localize.Routes.Request,
          Localize.VerifiedRoutes,
          Localize.Routes.LocalizedHelpers
        ],
        "HTML Helpers": [
          Localize.HTML,
          Localize.HTML.Currency,
          Localize.HTML.Territory,
          Localize.HTML.Subdivision,
          Localize.HTML.Locale,
          Localize.HTML.Unit,
          Localize.HTML.Month,
          Localize.HTML.Message,
          Localize.HTML.Message.UnknownMarkupError,
          Localize.HTML.Hreflang,
          Localize.HTML.Document,
          Localize.HTML.LanguageSwitcher,
          Localize.RelativeUrlError
        ]
      ],
      skip_undefined_reference_warnings_on: ["CHANGELOG.md", "Localize.AcceptLanguage"]
    ]
  end

  def application do
    [
      extra_applications: [:logger]
    ]
  end

  defp deps do
    [
      {:localize, "~> 1.12"},
      {:credo, "~> 1.7", only: [:dev, :test], runtime: false},
      {:plug, "~> 1.9"},
      {:gettext, "~> 1.0"},
      {:phoenix, "~> 1.7", optional: true},
      {:phoenix_html, "~> 4.0"},
      {:phoenix_html_helpers, "~> 1.0"},
      {:phoenix_live_view, "~> 1.0", optional: true},
      {:lazy_html, ">= 0.1.0", only: :test},
      {:ex_doc, "~> 0.34", only: [:dev, :release], runtime: false},
      {:dialyxir, "~> 1.0", only: :dev, runtime: false}
    ] ++ maybe_json_polyfill()
  end

  defp maybe_json_polyfill do
    if Code.ensure_loaded?(:json) do
      []
    else
      [{:json_polyfill, "~> 0.2 or ~> 1.0"}]
    end
  end

  # Test fixtures from test/support, and the router modules Phoenix
  # generates from them. Library code is never listed here.
  defp coverage_ignore_modules do
    [
      ~r/^MyApp(Web)?\./,
      MyAppWeb,
      MyModule,
      MyPlugRouter,
      SimplePlugRouter,
      Localize.Route.TestHelper,
      FaceController,
      NotLocalizedController,
      PageController,
      UserController,
      VisageController
    ]
  end

  defp elixirc_paths(:test) do
    ["lib", "test/support"]
  end

  defp elixirc_paths(:dev) do
    ["lib"]
  end

  defp elixirc_paths(_) do
    ["lib"]
  end

  # Ensure CLDR locale data for the locales referenced in tests is
  # present before the suite runs. The download is a no-op when the
  # cache is already populated, so the alias is cheap on warm
  # developer machines.
  defp aliases do
    [
      test: [&download_test_locales/1, "test"]
    ]
  end

  # The configured `:supported_locales`, and `fa`, which the language
  # switcher tests name in itself as a language outside them. Localize does
  # not download a locale at run time by default, so its data must be in
  # the cache before the suite runs. A task runs once per invocation, so it
  # is re-enabled for the second download.
  defp download_test_locales(_arguments) do
    Mix.Task.run("localize.download_locales")
    Mix.Task.reenable("localize.download_locales")
    Mix.Task.run("localize.download_locales", ["fa"])
  end
end
