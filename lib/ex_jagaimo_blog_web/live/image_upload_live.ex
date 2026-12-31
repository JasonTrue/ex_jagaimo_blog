defmodule ExJagaimoBlogWeb.ImageUploadLive do
  @moduledoc """
  Shared image-upload component used by every multi-image upload scenario
  (blog favicon/hero, TipTap post-embedding, author bio images) -- file
  picker, drag-and-drop, or clipboard paste, with a per-image alt text
  field, an active/inactive toggle, and deletion, uploading directly to S3
  using short-lived STS-vended credentials (see `ExJagaimoBlog.Images.Sts`).

  A blog can keep several images of a type. `favicon` allows at most one
  *active* image at a time (picking one deactivates any previously active
  favicon); every other type allows zero or more active images
  independently. The first image uploaded for a type auto-activates;
  later ones start inactive until explicitly picked. See
  `ExJagaimoBlog.Images.activate_image/1`.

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
    * `"draft_token"` -- for `post_embed` uploads on a not-yet-saved post,
      instead of `"post_id"` (there's no real post to point at yet). A
      client-held id scoping the listing/creation of images to that one
      in-progress draft. See `ExJagaimoBlogWeb.PostController.new/2`.

  `post_embed` renders headless (visually hidden, `class="sr-only"`): the
  TipTap editor itself owns the "Insert image" affordance (a toolbar
  button that clicks this component's hidden file input, plus direct
  paste/drop onto the editor -- see `assets/js/tiptap_editor.js`), so
  there's no gallery, alt text, or active-toggle UI to show here for this
  type, just the upload mechanics. When an upload completes,
  `handle_progress/3` pushes an `"image-ready"` client event (relayed by
  the `ImagePaste` hook into a plain `image-ready` DOM CustomEvent) so the
  editor can insert the image immediately with no extra click.
  """
  use ExJagaimoBlogWeb, :live_view

  alias ExJagaimoBlog.Accounts
  alias ExJagaimoBlog.Blogs
  alias ExJagaimoBlog.Galleries
  alias ExJagaimoBlog.Images
  alias ExJagaimoBlog.Images.Image

  @max_file_size 10_000_000
  @max_entries 20
  @accepted_extensions ~w(.jpg .jpeg .png .gif .webp)
  @alt_text_save_delay_ms 1_000

  def mount(_params, session, socket) do
    with {:ok, user} <- fetch_record(&Accounts.get_user!/1, session["user_id"]),
         {:ok, blog} <- fetch_record(&Blogs.get_blog!/1, session["blog_id"]),
         type when is_binary(type) <- session["type"],
         true <- authorized?(user, blog, type) do
      gallery = default_gallery_for(type, blog, user)

      socket =
        socket
        |> assign(
          authorized?: true,
          user: user,
          blog: blog,
          type: type,
          slug: session["slug"],
          post_id: session["post_id"],
          draft_token: session["draft_token"],
          gallery: gallery,
          images: list_images(gallery, blog.id, type, session["post_id"], session["draft_token"]),
          alt_text_state: %{},
          delete_errors: %{},
          pending_delete_id: nil,
          upload_error: nil
        )
        |> seed_alt_text_state()
        |> allow_upload(:image,
          accept: @accepted_extensions,
          max_entries: @max_entries,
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

  # favicon/hero/author_bio images belong to a default gallery -- resolve
  # (or create) it once at mount so both the images list and the
  # single_active-driven activate/deactivate UI are scoped by gallery_id,
  # not by a blog_id+type pair. post_embed and the legacy literal
  # "gallery" type have no default gallery.
  defp default_gallery_for("favicon", blog, _user) do
    {:ok, gallery} = Galleries.get_or_create_favicon_gallery(blog.id)
    gallery
  end

  defp default_gallery_for("hero", blog, _user) do
    {:ok, gallery} = Galleries.get_or_create_hero_gallery(blog.id)
    gallery
  end

  defp default_gallery_for("author_bio", blog, user) do
    {:ok, gallery} = Galleries.get_or_create_author_bio_gallery(blog.id, user.id)
    gallery
  end

  defp default_gallery_for(_other_type, _blog, _user), do: nil

  defp list_images(%Galleries.Gallery{} = gallery, _blog_id, _type, _post_id, _draft_token) do
    Images.list_images_for_gallery(gallery.id)
  end

  defp list_images(nil, blog_id, type, post_id, draft_token) do
    Images.list_images_for(blog_id, type: type, post_id: post_id, draft_token: draft_token)
  end

  defp single_active_gallery?(%Galleries.Gallery{single_active: true}), do: true
  defp single_active_gallery?(_gallery), do: false

  @doc false
  def presign_entry(
        entry,
        socket,
        request_fn \\ Application.get_env(:ex_jagaimo_blog, :aws_request_fn, &ExAws.request/2)
      ) do
    %{user: user, blog: blog, type: type, slug: slug} = socket.assigns
    key = Images.path_for(user.id, blog.id, type, slug || entry.uuid)

    case Images.Sts.presigned_upload_url(blog, key, request_fn) do
      {:ok, result} ->
        {:ok, %{uploader: "S3", key: result.key, url: result.upload_url}, socket}

      {:error, _reason} ->
        # The :external error tuple's 2nd element must be a map -- it's
        # threaded through as upload_errors/2's {:external_metadata_failure,
        # error_meta} and rendered by error_to_string/1 below.
        {:error, %{reason: :presign_failed}, socket}
    end
  end

  def handle_event("validate", params, socket) do
    alt_text_params = params["alt_text"] || %{}

    socket =
      Enum.reduce(alt_text_params, socket, fn {id_str, text}, socket ->
        update_alt_text_state(socket, id_str, text)
      end)

    socket =
      case params["_target"] do
        ["alt_text", id_str] -> schedule_alt_text_save(socket, id_str)
        _other -> socket
      end

    {:noreply, socket}
  end

  def handle_event("save_alt_text", %{"id" => id_str}, socket) do
    {:noreply, save_alt_text(socket, id_str)}
  end

  def handle_event("cancel-upload", %{"ref" => ref}, socket) do
    {:noreply, cancel_upload(socket, :image, ref)}
  end

  def handle_event("activate", %{"id" => id_str}, socket) do
    {:noreply, apply_activation(socket, id_str, &Images.activate_image/1)}
  end

  def handle_event("deactivate", %{"id" => id_str}, socket) do
    {:noreply, apply_activation(socket, id_str, &Images.deactivate_image/1)}
  end

  def handle_event("delete-image", %{"id" => id_str}, socket) do
    {:noreply, assign(socket, pending_delete_id: id_str)}
  end

  def handle_event("cancel-delete", _params, socket) do
    {:noreply, assign(socket, pending_delete_id: nil)}
  end

  def handle_event("delete-image-confirmed", %{"id" => id_str}, socket) do
    socket = assign(socket, pending_delete_id: nil)

    case find_image(socket, id_str) do
      nil ->
        {:noreply, socket}

      image ->
        case Images.delete_image(image) do
          {:ok, _} ->
            images = Enum.reject(socket.assigns.images, &(to_string(&1.id) == id_str))
            alt_text_state = Map.delete(socket.assigns.alt_text_state, id_str)
            {:noreply, assign(socket, images: images, alt_text_state: alt_text_state)}

          {:error, _reason} ->
            delete_errors =
              Map.put(
                socket.assigns.delete_errors,
                id_str,
                "Could not delete this image. Please try again."
              )

            {:noreply, assign(socket, delete_errors: delete_errors)}
        end
    end
  end

  def handle_info({:save_alt_text, id_str, text}, socket) do
    socket =
      case socket.assigns.alt_text_state[id_str] do
        %{text: ^text} -> save_alt_text(socket, id_str)
        _other -> socket
      end

    {:noreply, socket}
  end

  defp apply_activation(socket, id_str, activation_fn) do
    case find_image(socket, id_str) do
      nil ->
        socket

      image ->
        {:ok, _image} = activation_fn.(image)

        images =
          list_images(
            socket.assigns.gallery,
            socket.assigns.blog.id,
            socket.assigns.type,
            socket.assigns.post_id,
            socket.assigns.draft_token
          )

        assign(socket, images: images)
    end
  end

  defp find_image(socket, id_str) do
    Enum.find(socket.assigns.images, &(to_string(&1.id) == id_str))
  end

  defp update_alt_text_state(socket, id_str, text) do
    state = alt_text_state_for(socket, id_str)
    put_alt_text_state(socket, id_str, %{state | text: text})
  end

  defp schedule_alt_text_save(socket, id_str) do
    state = alt_text_state_for(socket, id_str)
    if state.save_ref, do: Process.cancel_timer(state.save_ref)

    ref =
      Process.send_after(self(), {:save_alt_text, id_str, state.text}, @alt_text_save_delay_ms)

    put_alt_text_state(socket, id_str, %{state | save_ref: ref})
  end

  defp save_alt_text(socket, id_str) do
    state = alt_text_state_for(socket, id_str)
    image = find_image(socket, id_str)

    cond do
      is_nil(image) ->
        socket

      state.text == state.saved ->
        socket

      true ->
        case Images.update_image(image, %{alt_text: state.text}) do
          {:ok, updated} ->
            socket
            |> replace_image(updated)
            |> put_alt_text_state(id_str, %{state | saved: state.text, error: nil})

          {:error, _changeset} ->
            put_alt_text_state(
              socket,
              id_str,
              %{state | error: "Could not save the alt text. Please try again."}
            )
        end
    end
  end

  defp replace_image(socket, %Image{id: id} = updated) do
    images =
      Enum.map(socket.assigns.images, fn image -> if image.id == id, do: updated, else: image end)

    assign(socket, images: images)
  end

  defp alt_text_state_for(socket, id_str) do
    Map.get(socket.assigns.alt_text_state, id_str, %{
      text: "",
      saved: "",
      save_ref: nil,
      error: nil
    })
  end

  defp put_alt_text_state(socket, id_str, state) do
    assign(socket, alt_text_state: Map.put(socket.assigns.alt_text_state, id_str, state))
  end

  defp seed_alt_text_state(socket) do
    alt_text_state =
      Enum.reduce(socket.assigns.images, socket.assigns.alt_text_state, fn image, acc ->
        id_str = to_string(image.id)

        Map.put_new(acc, id_str, %{
          text: image.alt_text || "",
          saved: image.alt_text || "",
          save_ref: nil,
          error: nil
        })
      end)

    assign(socket, alt_text_state: alt_text_state)
  end

  defp dirty?(assigns) do
    assigns.uploads.image.entries != [] or
      Enum.any?(assigns.alt_text_state, fn {_id, state} -> state.text != state.saved end)
  end

  def handle_progress(:image, entry, socket) do
    if entry.done? do
      result =
        consume_uploaded_entry(socket, entry, fn %{key: key} ->
          {:ok, %{key: key, uuid: entry.uuid}}
        end)

      attrs = %{
        user_id: socket.assigns.user.id,
        blog_id: socket.assigns.blog.id,
        post_id: socket.assigns.post_id,
        draft_token: socket.assigns.draft_token,
        gallery_id: socket.assigns.gallery && socket.assigns.gallery.id,
        type: socket.assigns.type,
        uuid: result.uuid,
        s3_key: result.key
      }

      case Images.create_image(attrs) do
        {:ok, image} ->
          socket =
            socket
            |> assign(images: [image | socket.assigns.images], upload_error: nil)
            |> seed_alt_text_state()
            |> maybe_push_image_ready(image)

          {:noreply, socket}

        {:error, _changeset} ->
          {:noreply,
           assign(socket, upload_error: "Could not save the uploaded image. Please try again.")}
      end
    else
      {:noreply, socket}
    end
  end

  @doc false
  def error_to_string(:too_large), do: "That file is too large."
  def error_to_string(:too_many_files), do: "Too many files were selected at once."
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

  def render(%{type: "post_embed"} = assigns) do
    ~H"""
    <div>
      <div
        id={"image-upload-#{@blog.id}-#{@type}"}
        data-post-embed-upload
        phx-hook="ImagePaste"
        data-dirty={to_string(dirty?(assigns))}
        class="sr-only"
      >
        <form id={"image-upload-form-#{@blog.id}-#{@type}"} phx-change="validate">
          <.live_file_input upload={@uploads.image} aria-label={"Upload #{@type}"} />
        </form>
      </div>

      <p :for={err <- upload_errors(@uploads.image)} class="text-error text-sm">
        {error_to_string(err)}
      </p>
      <p :if={@upload_error} class="text-error text-sm">{@upload_error}</p>
    </div>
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
      class="space-y-3 focus:outline focus:outline-2 focus:outline-primary rounded"
    >
      <p class="text-sm font-medium">Upload {@type}</p>

      <form id={"image-upload-form-#{@blog.id}-#{@type}"} phx-change="validate">
        <.live_file_input upload={@uploads.image} aria-label={"Upload #{@type}"} />

        <p class="text-xs opacity-70">
          Drag and drop images onto this box, or click here and paste one.
        </p>

        <p :for={err <- upload_errors(@uploads.image)} class="text-error text-sm">
          {error_to_string(err)}
        </p>

        <div :for={entry <- @uploads.image.entries} class="flex items-center gap-2">
          <.live_img_preview entry={entry} class="size-16 object-cover rounded" />
          <progress value={entry.progress} max="100" class="progress w-32">{entry.progress}%</progress>
          <button
            type="button"
            phx-click="cancel-upload"
            phx-value-ref={entry.ref}
            class="btn btn-xs btn-ghost"
          >
            Cancel
          </button>
          <p :for={err <- upload_errors(@uploads.image, entry)} class="text-error text-sm">
            {error_to_string(err)}
          </p>
        </div>

        <p :if={@upload_error} class="text-error text-sm">{@upload_error}</p>

        <div :for={image <- @images} class="flex items-center gap-2 border-t border-base-300 pt-2">
          <img
            src={Images.public_url(image, @blog)}
            alt={image.alt_text || ""}
            class="size-16 object-cover rounded"
          />

          <% state = alt_text_state_for_render(@alt_text_state, image) %>

          <div class="flex-1 space-y-1">
            <input
              type="text"
              name={"alt_text[#{image.id}]"}
              value={state.text}
              phx-blur="save_alt_text"
              phx-value-id={image.id}
              placeholder="Alt text"
              class="input input-bordered input-sm w-full"
            />

            <p :if={state.error} class="text-error text-sm">{state.error}</p>
            <p :if={!state.error and state.text == state.saved} class="text-success text-sm">
              Saved.
            </p>

            <label :if={single_active_gallery?(@gallery)} class="flex items-center gap-1 text-xs">
              <input
                type="radio"
                name={"active-#{@blog.id}-#{@type}"}
                checked={image.active}
                phx-click="activate"
                phx-value-id={image.id}
                class="radio radio-xs"
              /> Active
            </label>

            <label :if={!single_active_gallery?(@gallery)} class="flex items-center gap-1 text-xs">
              <input
                type="checkbox"
                checked={image.active}
                phx-click={if image.active, do: "deactivate", else: "activate"}
                phx-value-id={image.id}
                class="checkbox checkbox-xs"
              /> Active
            </label>
          </div>

          <p :if={@delete_errors[to_string(image.id)]} class="text-error text-sm">
            {@delete_errors[to_string(image.id)]}
          </p>

          <div :if={@pending_delete_id == to_string(image.id)} class="flex items-center gap-1">
            <span class="text-xs">Really delete?</span>
            <button
              type="button"
              phx-click="delete-image-confirmed"
              phx-value-id={image.id}
              class="btn btn-xs btn-error"
            >
              Yes
            </button>
            <button type="button" phx-click="cancel-delete" class="btn btn-xs btn-ghost">
              Cancel
            </button>
          </div>

          <button
            :if={@pending_delete_id != to_string(image.id)}
            type="button"
            phx-click="delete-image"
            phx-value-id={image.id}
            class="btn btn-xs btn-ghost text-error"
          >
            Delete
          </button>
        </div>
      </form>
    </div>
    """
  end

  defp maybe_push_image_ready(%{assigns: %{type: "post_embed", blog: blog}} = socket, image) do
    push_event(socket, "image-ready", %{
      url: Images.public_url(image, blog),
      alt: image.alt_text || ""
    })
  end

  defp maybe_push_image_ready(socket, _image), do: socket

  defp alt_text_state_for_render(alt_text_state, image) do
    Map.get(alt_text_state, to_string(image.id), %{
      text: image.alt_text || "",
      saved: image.alt_text || "",
      error: nil
    })
  end
end
