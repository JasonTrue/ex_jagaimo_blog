defmodule ExJagaimoBlog.Blogs.PostHistoryWorker do
  @moduledoc """
  Tidies the history of posts nobody has changed for a while. Runs daily in
  production only (see `config/prod.exs`): a development database can name the
  live site's image storage.
  """
  use Oban.Worker, queue: :images, max_attempts: 3

  alias ExJagaimoBlog.Blogs.PostHistory
  alias ExJagaimoBlog.Readonly

  @impl Oban.Worker
  def perform(_job) do
    if Readonly.enabled?(), do: {:snooze, 600}, else: PostHistory.clean_up()
  end
end
