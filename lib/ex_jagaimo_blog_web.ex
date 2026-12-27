defmodule ExJagaimoBlogWeb do
  @moduledoc """
  The entrypoint for defining your web interface, such
  as controllers, views, channels and so on.

  This can be used in your application as:

      use ExJagaimoBlogWeb, :controller
      use ExJagaimoBlogWeb, :html

  The definitions below will be executed for every view,
  controller, etc, so keep them short and clean, focused
  on imports, uses and aliases.

  Do NOT define functions inside the quoted expressions
  below. Instead, define any helper function in modules
  and import those modules here.
  """

  def static_paths, do: ~w(css fonts images js favicon.ico robots.txt)

  def controller do
    quote do
      use Phoenix.Controller, formats: [html: "HTML", json: "JSON", atom: "HTML"]

      import Plug.Conn
      import Phoenix.LiveView.Controller
      use Gettext, backend: ExJagaimoBlogWeb.Gettext

      unquote(verified_routes())
    end
  end

  def html do
    quote do
      use Phoenix.Component

      # Include shared imports and aliases for views
      unquote(html_helpers())
    end
  end

  def live_view do
    quote do
      use Phoenix.LiveView,
        layout: {ExJagaimoBlogWeb.Layouts, :live}

      unquote(html_helpers())
    end
  end

  def live_component do
    quote do
      use Phoenix.LiveComponent

      unquote(html_helpers())
    end
  end

  def router do
    quote do
      use Phoenix.Router

      import Phoenix.LiveView.Router
      import Plug.Conn
      import Phoenix.Controller
      unquote(verified_routes())
    end
  end

  def channel do
    quote do
      use Phoenix.Channel
      use Gettext, backend: ExJagaimoBlogWeb.Gettext
    end
  end

  def verified_routes do
    quote do
      use Phoenix.VerifiedRoutes,
        endpoint: ExJagaimoBlogWeb.Endpoint,
        router: ExJagaimoBlogWeb.Router,
        statics: ExJagaimoBlogWeb.static_paths()
    end
  end

  defp html_helpers do
    quote do
      # Use all HTML functionality (forms, tags, etc)
      import Phoenix.HTML
      import Phoenix.HTML.Form
      use PhoenixHTMLHelpers

      # Import basic rendering functionality (render, render_layout, etc)
      import ExJagaimoBlogWeb.CommonViewHelpers
      import ExJagaimoBlogWeb.ErrorHelpers

      # ExJagaimoBlogWeb.ErrorHelpers already defines translate_error/1 (used by
      # the existing error_tag/2 helper), so exclude CoreComponents' own copy to
      # avoid an ambiguous-call compile error if both are ever called unqualified.
      import ExJagaimoBlogWeb.CoreComponents, except: [translate_error: 1]
      use Gettext, backend: ExJagaimoBlogWeb.Gettext
      import Phoenix.LiveView.Helpers
      import Phoenix.Component

      unquote(verified_routes())
    end
  end

  @doc """
  When used, dispatch to the appropriate controller/html/etc.
  """
  defmacro __using__(which) when is_atom(which) do
    apply(__MODULE__, which, [])
  end
end
