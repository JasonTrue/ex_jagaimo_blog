defmodule ExJagaimoBlog.Release do
  @moduledoc """
    Runs ecto migrations and other release tasks
  """
  @app :ex_jagaimo_blog

  require Logger

  def migrate do
    print_context()

    for repo <- repos() do
      {:ok, _, _} = Ecto.Migrator.with_repo(repo, &Ecto.Migrator.run(&1, :up, all: true))
    end
  end

  def rollback(repo, version) do
    print_context()
    {:ok, _, _} = Ecto.Migrator.with_repo(repo, &Ecto.Migrator.run(&1, :down, to: version))
  end

  @doc """
  Creates the post search index if it doesn't already exist, then reindexes
  all posts. Safe to run on every deploy.
  """
  def reindex_all_posts do
    print_context()
    {:ok, _} = Application.ensure_all_started(@app)

    unless ExJagaimoBlog.Search.post_index_exists?() do
      {:ok, _} = ExJagaimoBlog.Search.create_post_index()
    end

    {:ok, _} = ExJagaimoBlog.Search.reindex_posts()
  end

  @doc """
  Backfills `social_image_url` for any post missing it --
  see `ExJagaimoBlog.Blogs.backfill_social_card_fields/0`. Idempotent,
  safe to run repeatedly.
  """
  def backfill_social_cards do
    print_context()
    {:ok, _} = Application.ensure_all_started(@app)

    ExJagaimoBlog.Blogs.backfill_social_card_fields()
  end

  @doc "See `ExJagaimoBlog.Blogs.clear_backfilled_summaries/0`. Needed only once."
  def clear_backfilled_summaries do
    print_context()
    {:ok, _} = Application.ensure_all_started(@app)

    ExJagaimoBlog.Blogs.clear_backfilled_summaries()
  end

  defp repos do
    Application.load(@app)
    Application.fetch_env!(@app, :ecto_repos)
  end

  defp print_context do
    config = Enum.into(ExJagaimoBlog.Repo.config(), %{})
    hostname = Map.get(config, :hostname, "???")
    database = Map.get(config, :database, "???")
    Logger.info("Postgres Host: #{hostname} DB: #{database}")
  end
end
