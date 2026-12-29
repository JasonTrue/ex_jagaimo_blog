defmodule ExJagaimoBlogWeb.ImageUploadLive do
  @moduledoc """
  Shared image-upload component used by every single-image upload scenario
  (blog favicon/hero, TipTap post-embedding, author bio images) -- file
  picker, drag-and-drop, or clipboard paste,
  with an alt text field, uploading directly to S3 using short-lived
  STS-vended credentials (see `ExJagaimoBlog.Images.Sts`).

  Embedded into existing controller-rendered pages via
  `Phoenix.LiveView.Controller.live_render/3`, passing a `session` map with:

    * `"user_id"` -- always the *currently authenticated* user's id (the
      uploader/owner), never a caller-chosen target user. For `author_bio`
      uploads this is what makes the image "belong" to the right person --
      there's no separate owner/subject distinction.
    * `"blog_id"`
    * `"type"` -- one of `ExJagaimoBlog.Images.Image.types/0`
    * `"slug"` -- the owning Post/Gallery's slug, when one already exists
    * `"post_id"` -- for `post_embed` uploads, once the post has been saved
  """
  use ExJagaimoBlogWeb, :live_view

  alias ExJagaimoBlog.Accounts
  alias ExJagaimoBlog.Blogs
  alias ExJagaimoBlog.Images
  alias ExJagaimoBlog.Images.Image
  alias ExJagaimoBlog.Images.Sts

  @max_file_size 10_000_000
  @accepted_extensions ~w(.jpg .jpeg .png .gif .webp)
  @alt_text_save_delay_ms 1_000

  def mount(_params, session, socket) do
    with {:ok, user} <- fetch_record(&Accounts.get_user!/1, session["user_id"]),
         {:ok, blog} <- fetch_record(&Blogs.get_blog!/1, session["blog_id"]),
         type when is_binary(type) <- session["type"],
         true <- authorized?(user, blog, type) do
      uploaded_image = Images.latest_image_for(blog.id, type)
      initial_alt_text = (uploaded_image && uploaded_image.alt_text) || ""

      socket =
        socket
        |> assign(
          authorized?: true,
          user: user,
          blog: blog,
          type: type,
          slug: session["slug"],
          post_id: session["post_id"],
          alt_text: initial_alt_text,
          alt_text_saved: initial_alt_text,
          alt_text_save_ref: nil,
          uploaded_image: uploaded_image,
          save_error: nil
        )
        |> allow_upload(:image,
          accept: @accepted_extensions,
          max_entries: 1,
          max_file_size: @max_file_size,
          auto_upload: true,
          external: &presign_entry/2,
          progress: &handle_progress/3
        )

      {:ok, socket}
    else
      _ -> {:ok, assign(socket, authorized?: false)}
    end
  end

  defp fetch_record(_get_fn, nil), do: :error

  defp fetch_record(get_fn, id) do
    {:ok, get_fn.(id)}
  rescue
    Ecto.NoResultsError -> :error
  end

  defp authorized?(user, blog, type) do
    type in Image.types() && (Blogs.author?(user, blog) || user.is_admin)
  end

  @doc false
  def presign_entry(entry, socket, request_fn \\ &ExAws.request/2) do
    %{user: user, blog: blog, type: type, slug: slug} = socket.assigns
    key = Images.path_for(user.id, blog.id, type, slug || entry.uuid)

    case Sts.presigned_upload_url(blog, key, request_fn) do
      {:ok, result} ->
        {:ok, %{uploader: "S3", key: result.key, url: result.upload_url}, socket}

      {:error, _reason} ->
        # The :external error tuple's 2nd element must be a map -- it's
        # threaded through as upload_errors/2's {:external_metadata_failure,
        # error_meta} and rendered by error_to_string/1 below.
        {:error, %{reason: :presign_failed}, socket}
    end
  end

  def handle_event("validate", %{"alt_text" => alt_text} = params, socket) do
    socket = assign(socket, alt_text: alt_text)

    socket =
      if params["_target"] == ["alt_text"] do
        schedule_alt_text_save(socket)
      else
        socket
      end

    {:noreply, socket}
  end

  def handle_event("save_alt_text", _params, socket) do
    {:noreply, save_alt_text(socket)}
  end

  def handle_event("cancel-upload", %{"ref" => ref}, socket) do
    {:noreply, cancel_upload(socket, :image, ref)}
  end

  def handle_info({:save_alt_text, alt_text}, socket) do
    socket =
      if socket.assigns.alt_text == alt_text do
        save_alt_text(socket)
      else
        socket
      end

    {:noreply, socket}
  end

  defp schedule_alt_text_save(socket) do
    if ref = socket.assigns.alt_text_save_ref, do: Process.cancel_timer(ref)

    ref =
      Process.send_after(
        self(),
        {:save_alt_text, socket.assigns.alt_text},
        @alt_text_save_delay_ms
      )

    assign(socket, alt_text_save_ref: ref)
  end

  defp save_alt_text(socket) do
    %{alt_text: alt_text, alt_text_saved: alt_text_saved, uploaded_image: uploaded_image} =
      socket.assigns

    cond do
      is_nil(uploaded_image) ->
        socket

      alt_text == alt_text_saved ->
        socket

      true ->
        case Images.update_image(uploaded_image, %{alt_text: alt_text}) do
          {:ok, image} ->
            assign(socket, uploaded_image: image, alt_text_saved: alt_text, save_error: nil)

          {:error, _changeset} ->
            assign(socket, save_error: "Could not save the alt text. Please try again.")
        end
    end
  end

  defp dirty?(assigns) do
    assigns.uploads.image.entries != [] or
      (assigns.uploaded_image != nil and assigns.alt_text != assigns.alt_text_saved)
  end

  def handle_progress(:image, entry, socket) do
    if entry.done? do
      [result] =
        consume_uploaded_entries(socket, :image, fn %{key: key}, entry ->
          {:ok, %{key: key, uuid: entry.uuid}}
        end)

      attrs = %{
        user_id: socket.assigns.user.id,
        blog_id: socket.assigns.blog.id,
        post_id: socket.assigns.post_id,
        type: socket.assigns.type,
        uuid: result.uuid,
        s3_key: result.key,
        alt_text: socket.assigns.alt_text
      }

      case Images.create_image(attrs) do
        {:ok, image} ->
          {:noreply,
           assign(socket,
             uploaded_image: image,
             alt_text_saved: socket.assigns.alt_text,
             save_error: nil
           )}

        {:error, _changeset} ->
          {:noreply,
           assign(socket, save_error: "Could not save the uploaded image. Please try again.")}
      end
    else
      {:noreply, socket}
    end
  end

  @doc false
  def error_to_string(:too_large), do: "That file is too large."
  def error_to_string(:too_many_files), do: "Only one file can be uploaded here."
  def error_to_string(:not_accepted), do: "That file type isn't supported."
  def error_to_string(:external_client_failure), do: "The upload to S3 failed. Please try again."

  def error_to_string({:external_metadata_failure, %{reason: :presign_failed}}),
    do: "Could not get upload credentials. Please try again."

  def error_to_string(_other), do: "Something went wrong with this upload. Please try again."

  def render(%{authorized?: false} = assigns) do
    ~H"""
    <p class="text-error">You are not authorized to upload images here.</p>
    """
  end

  def render(assigns) do
    ~H"""
    <div
      id={"image-upload-#{@blog.id}-#{@type}"}
      phx-hook="ImagePaste"
      phx-drop-target={@uploads.image.ref}
      tabindex="0"
      data-dirty={to_string(dirty?(assigns))}
      class="space-y-2 focus:outline focus:outline-2 focus:outline-primary rounded"
    >
      <p class="text-sm font-medium">Upload {@type}</p>

      <form id={"image-upload-form-#{@blog.id}-#{@type}"} phx-change="validate">
        <.live_file_input upload={@uploads.image} />

        <p class="text-xs opacity-70">
          Drag and drop an image onto this box, or click here and paste one.
        </p>

        <input
          type="text"
          name="alt_text"
          value={@alt_text}
          phx-blur="save_alt_text"
          placeholder="Alt text"
          class="input input-bordered input-sm w-full"
        />
      </form>

      <p :for={err <- upload_errors(@uploads.image)} class="text-error text-sm">
        {error_to_string(err)}
      </p>

      <div :for={entry <- @uploads.image.entries} class="flex items-center gap-2">
        <.live_img_preview entry={entry} class="size-16 object-cover rounded" />
        <progress value={entry.progress} max="100" class="progress w-32">{entry.progress}%</progress>
        <button type="button" phx-click="cancel-upload" phx-value-ref={entry.ref} class="btn btn-xs btn-ghost">
          Cancel
        </button>
        <p :for={err <- upload_errors(@uploads.image, entry)} class="text-error text-sm">
          {error_to_string(err)}
        </p>
      </div>

      <p :if={@save_error} class="text-error text-sm">{@save_error}</p>

      <div :if={@uploaded_image} class="flex items-center gap-2">
        <img
          src={Images.public_url(@uploaded_image, @blog)}
          alt={@uploaded_image.alt_text || ""}
          class="size-16 object-cover rounded"
        />
        <p :if={@alt_text == @alt_text_saved} class="text-success text-sm">Saved.</p>
      </div>
    </div>
    """
  end
end
