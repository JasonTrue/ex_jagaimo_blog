defmodule ExJagaimoBlog.Blogs.PostHistoryWorker do
  @moduledoc """
  Tidies the history of posts nobody has changed for a while. Runs daily.
  """
  use Oban.Worker, queue: :images, max_attempts: 3

  alias ExJagaimoBlog.Blogs.PostHistory
  alias ExJagaimoBlog.Readonly

  @impl Oban.Worker
  def perform(_job) do
    if Readonly.enabled?(), do: {:snooze, 600}, else: PostHistory.clean_up()
  end
end
