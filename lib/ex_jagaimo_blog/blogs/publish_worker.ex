defmodule ExJagaimoBlog.Blogs.PublishWorker do
  @moduledoc """
  Publishes a scheduled post when its time comes.

  Changing a post's time adds another job, so a job only acts on what the post
  says now.
  """
  use Oban.Worker, queue: :publishing

  alias ExJagaimoBlog.Blogs
  alias ExJagaimoBlog.Readonly

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"post_id" => post_id}}) do
    if Readonly.enabled?() do
      {:snooze, 60}
    else
      case Blogs.publish_scheduled_post(post_id) do
        {:ok, _post} -> :ok
        :not_scheduled -> :ok
        {:early, seconds} -> {:snooze, seconds}
        {:error, changeset} -> {:error, inspect(changeset.errors)}
      end
    end
  end
end
