defmodule ExJagaimoBlogWeb.Router do
  use ExJagaimoBlogWeb, :router

  import ExJagaimoBlogWeb.UserAuth

  pipeline :browser do
    plug :accepts, ["html", "atom"]
    plug :put_root_layout, html: {ExJagaimoBlogWeb.Layouts, :root}
    plug :fetch_session
    plug :fetch_live_flash
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug :fetch_current_scope_for_user
    plug ExJagaimoBlogWeb.Plugs.CookieConsent
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/", ExJagaimoBlogWeb do
    pipe_through :browser

    get "/", LandingController, :index
    get "/feed.atom", PostController, :feed, as: :atom_feed
    get "/search", SearchController, :index
    # Must come before resources "/posts" below -- otherwise GET
    # /posts/:id (:show) would swallow "drafts" as the :id param.
    get "/posts/drafts", PostController, :drafts
    resources "/posts", PostController, except: [:create]
    patch "/posts/:id/autosave", PostController, :autosave
    resources "/blogs", BlogController
    get "/admin/settings", SiteSettingsController, :edit
    put "/admin/settings", SiteSettingsController, :update
    post "/cookie-consent", CookieConsentController, :create
    get "/privacy-policy", LegalController, :privacy
    get "/cookie-policy", LegalController, :cookies
    get "/authors/:id", AuthorController, :show

    # Plain "/archive.atom" has no dynamic segment to carry the suffix (a
    # route like "/:year.atom" isn't valid - Plug's router only allows
    # letters, numbers, and underscore after a ":" capture), so unlike
    # every route below, it needs its own literal route.
    get "/archive.atom", PostController, :index, as: :archive_atom

    scope "/archive" do
      get "/tags/*tags", PostController, :index, as: :tags_archive
      get "/", PostController, :index, as: :archive
      get "/:year", PostController, :index
      get "/:year/:month", PostController, :index
      get "/:year/:month/:day", PostController, :index
      get "/:year/:month/:day/:id", PostController, :show, as: :post_permalink
    end
  end

  # Other scopes may use custom stacks.
  # scope "/api", ExJagaimoBlogWeb do
  #   pipe_through :api
  # end

  # Enables LiveDashboard only for development
  #
  # If you want to use the LiveDashboard in production, you should put
  # it behind authentication and allow only admins to access it.
  # If your application does not have an admins-only section yet,
  # you can use Plug.BasicAuth to set up some basic authentication
  # as long as you are also using SSL (which you should anyway).
  if Mix.env() in [:dev, :test] do
    import Phoenix.LiveDashboard.Router

    scope "/" do
      pipe_through :browser
      live_dashboard "/dashboard", metrics: ExJagaimoBlogWeb.Telemetry
    end
  end

  if Mix.env() == :dev do
    forward "/dev/mailbox", Plug.Swoosh.MailboxPreview
  end

  ## Authentication routes

  scope "/", ExJagaimoBlogWeb do
    pipe_through [:browser, :redirect_if_user_is_authenticated]

    get "/users/register", UserRegistrationController, :new
    post "/users/register", UserRegistrationController, :create
  end

  scope "/", ExJagaimoBlogWeb do
    pipe_through [:browser, :require_authenticated_user]

    get "/users/settings", UserSettingsController, :edit
    put "/users/settings", UserSettingsController, :update
    get "/users/settings/confirm-email/:token", UserSettingsController, :confirm_email
  end

  scope "/", ExJagaimoBlogWeb do
    pipe_through [:browser]

    get "/users/log-in", UserSessionController, :new
    get "/users/log-in/:token", UserSessionController, :confirm
    post "/users/log-in", UserSessionController, :create
    delete "/users/log-out", UserSessionController, :delete
  end

  # Catch-all: must stay last, since a GET to "/*path" would otherwise
  # shadow every route defined after it.
  scope "/", ExJagaimoBlogWeb do
    pipe_through :browser

    get "/*path", LegacyRedirectController, :aspx
  end
end
