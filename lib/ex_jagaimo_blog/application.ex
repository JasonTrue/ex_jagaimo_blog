defmodule ExJagaimoBlog.Application do
  # See https://hexdocs.pm/elixir/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  def start(_type, _args) do
    children = [
      # Start the Ecto repository
      ExJagaimoBlog.Repo,
      {Oban, Application.fetch_env!(:ex_jagaimo_blog, Oban)},
      {Finch, name: ExJagaimoBlog.Search.Finch},
      {Finch, name: ExJagaimoBlog.WebSub.Finch},
      {Finch, name: ExJagaimoBlog.Summaries.Finch},
      # Start the Telemetry supervisor
      ExJagaimoBlogWeb.Telemetry,
      # Start the PubSub system
      {Phoenix.PubSub, name: ExJagaimoBlog.PubSub},
      # Start the Endpoint (http/https)
      ExJagaimoBlogWeb.Endpoint
      # Start a worker by calling: ExJagaimoBlog.Worker.start_link(arg)
      # {ExJagaimoBlog.Worker, arg}
    ]

    # See https://hexdocs.pm/elixir/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: ExJagaimoBlog.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  def config_change(changed, _new, removed) do
    ExJagaimoBlogWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
