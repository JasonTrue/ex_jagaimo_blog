defmodule ExJagaimoBlog.Images.DeleteImageWorker do
  @moduledoc """
  Deletes a single image's S3 object (then its DB row) in the background
  -- enqueued by `ExJagaimoBlog.Images.enqueue_removed_post_embeds/3` once a
  post is actually saved with that image no longer referenced in its
  story, so a slow or failing S3 call never blocks (or fails) that save.
  """

  use Oban.Worker, queue: :images, max_attempts: 5

  alias ExJagaimoBlog.Images
  alias ExJagaimoBlog.Images.Image
  alias ExJagaimoBlog.Repo

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"image_id" => image_id}}) do
    case Repo.get(Image, image_id) do
      # Already deleted (e.g. a retried job, or this image's deletion was
      # enqueued more than once) -- nothing left to do.
      nil -> :ok
      image -> with {:ok, _deleted} <- Images.delete_image(image), do: :ok
    end
  end
end
