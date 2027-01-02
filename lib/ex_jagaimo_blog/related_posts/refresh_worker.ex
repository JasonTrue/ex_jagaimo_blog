defmodule ExJagaimoBlog.RelatedPosts.RefreshWorker do
  @moduledoc """
  Refreshes related posts, soon after a post changes and once a day.
  """
  use Oban.Worker,
    queue: :related_posts,
    max_attempts: 3,
    unique: [period: :infinity, states: [:available, :scheduled, :retryable]]

  alias ExJagaimoBlog.Readonly
  alias ExJagaimoBlog.RelatedPosts

  @impl Oban.Worker
  def perform(_job) do
    if Readonly.enabled?(), do: {:snooze, 600}, else: RelatedPosts.refresh()
  end
end
