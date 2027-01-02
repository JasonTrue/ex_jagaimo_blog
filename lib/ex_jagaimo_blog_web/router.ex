defmodule ExJagaimoBlogWeb.Router do
  use ExJagaimoBlogWeb, :router

  import ExJagaimoBlogWeb.UserAuth
  import Oban.Web.Router
  import Phoenix.LiveDashboard.Router

  pipeline :browser do
    plug :accepts, ["html", "atom", "webmanifest"]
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
    get "/manifest.webmanifest", ManifestController, :show
    get "/search", SearchController, :index
    # Must come before resources "/posts" below -- otherwise GET
    # /posts/:id (:show) would swallow "drafts" as the :id param.
    get "/posts/drafts", PostController, :drafts
    resources "/posts", PostController, except: [:create]
    get "/posts/:id/preview", PostController, :preview
    post "/posts/:id/share", PostController, :share
    delete "/posts/:id/share", PostController, :stop_sharing
    get "/drafts/:token", SharedDraftController, :show
    get "/posts/:id/history", PostController, :history
    get "/posts/:id/history/:revision_id", PostController, :revision
    post "/posts/:id/history/:revision_id/restore", PostController, :restore
    patch "/posts/:id/autosave", PostController, :autosave
    delete "/posts/:id/autosave", PostController, :discard_autosave
    delete "/posts/:id/schedule", PostController, :cancel_schedule
    put "/posts/:id/unpublish", PostController, :unpublish
    put "/posts/:id/pin", PostController, :pin
    delete "/posts/:id/pin", PostController, :unpin
    put "/comments/:id/approve", CommentController, :approve
    put "/comments/:id/hide", CommentController, :hide
    resources "/blogs", BlogController
    resources "/pages", PageController, param: "slug"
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

  # No pipeline: crawlers need neither a session nor an html Accept header.
  scope "/", ExJagaimoBlogWeb do
    get "/robots.txt", SearchEngineController, :robots
    get "/sitemap.xml", SearchEngineController, :sitemap
  end

  # Other scopes may use custom stacks.
  # scope "/api", ExJagaimoBlogWeb do
  #   pipe_through :api
  # end

  # The plugs only guard the first HTTP request, so the dashboards also check
  # for an admin whenever their LiveView connects.
  @dashboard_on_mount [{ExJagaimoBlogWeb.UserAuth, :require_admin}]

  if Application.compile_env(:ex_jagaimo_blog, :sql_sandbox) do
    @dashboard_on_mount [ExJagaimoBlogWeb.SandboxOnMount | @dashboard_on_mount]
  end

  scope "/admin", ExJagaimoBlogWeb do
    pipe_through [:browser, :require_authenticated_user, :require_admin_user]

    get "/", AdminController, :index

    live_dashboard "/dashboard",
      metrics: ExJagaimoBlogWeb.Telemetry,
      on_mount: @dashboard_on_mount

    oban_dashboard "/oban",
      resolver: ExJagaimoBlogWeb.ObanResolver,
      logo_path: "/admin",
      on_mount: @dashboard_on_mount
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
end
