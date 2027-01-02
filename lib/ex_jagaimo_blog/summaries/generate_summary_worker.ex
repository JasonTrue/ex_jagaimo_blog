defmodule ExJagaimoBlog.Summaries.GenerateSummaryWorker do
  @moduledoc """
  Generates a post's social card description in the background, so a slow or
  failing provider never delays or fails the save that triggered it.
  """

  use Oban.Worker,
    queue: :summaries,
    max_attempts: 5,
    unique: [period: :infinity, states: [:available, :scheduled, :retryable]]

  require Logger

  alias ExJagaimoBlog.Blogs.Post
  alias ExJagaimoBlog.Repo
  alias ExJagaimoBlog.Summaries

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"post_id" => post_id}}) do
    case Repo.get(Post, post_id) do
      nil -> :ok
      post -> post |> Summaries.generate() |> handle_result(post_id)
    end
  end

  defp handle_result(:ok, _post_id), do: :ok
  defp handle_result({:error, {:retry, reason}}, _post_id), do: {:error, reason}

  defp handle_result({:error, {:permanent, reason}}, post_id) do
    Logger.warning("No summary generated for post #{post_id}: #{reason}")
    {:cancel, reason}
  end
end
