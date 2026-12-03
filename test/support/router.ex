require PageController

defmodule MyApp.Router do
  use MyAppWeb, :router
  use Localize.Routes, gettext: MyApp.Gettext, helpers: true

  # Nested routes to an arbitrary level (testing with 3)
  localize do
    get("/pages/:page", PageController, :show, assigns: %{key: :value})

    resources "/users", UserController do
      resources "/faces", FaceController, except: [:delete] do
        resources("/#{locale}/visages", VisageController)
      end
    end
  end

  # Interpolation, in every Gettext locale as `~q` requires
  localize do
    get("/#{locale}/locale/pages/:page", PageController, :show, as: "with_locale")
    get("/#{language}/language/pages/:page", PageController, :show, as: "with_language")
    get("/#{territory}/territory/pages/:page", PageController, :show, as: "with_territory")
  end

  # Specific set of locales
  localize [:en, :fr, :de] do
    resources("/comments", PageController, except: [:delete])
  end

  # Test all other verbs
  localize [:en, :fr, :de] do
    patch("/pages/:page", PageController, :update)
    delete("/pages/:page", PageController, :delete)
    post("/pages/:page", PageController, :create)
    options("/pages/:page", PageController, :options)
    head("/pages/:page", PageController, :head)
  end

  # Routes with existing :as is honoured
  localize "fr" do
    get("/chapters/:page", PageController, :show, as: "chap")
    put("/pages/:page", PageController, :update)
  end

  localize "de" do
    get("/kapitel/:page", PageController, :show)
    put("/seite/:page", PageController, :update)
  end

  localize "fr" do
    get("/columns/:page", PageController, :index)
  end

  localize "fr" do
    get("/pages/columns/:page", PageController, :index, as: :article)
  end

  # Live routes
  live_session :non_auth_user do
    scope "/user/", MyAppWeb do
      localize do
        post("/#{locale}/login", UserSessionController, :create)
      end
    end
  end

  localize_live_session :default do
    scope "/", MyAppWeb do
      localize do
        live("/#{locale}", HomeLiveController)
      end
    end
  end

  # Route options given as a module attribute
  @page_private %{section: :docs}

  localize [:en, :fr] do
    get("/#{locale}/sections/:page", PageController, :show, private: @page_private)
  end

  # Unlocalized route with translatable path elements
  get("/not_localized/:page", NotLocalizedController, :show)

  # Unlocalized route that shares the `page` helper and its bindings with
  # the localized page routes
  get("/admin/pages/:page", PageController, :edit)
end
