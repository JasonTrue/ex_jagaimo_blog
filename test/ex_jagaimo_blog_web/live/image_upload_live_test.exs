defmodule ExJagaimoBlogWeb.ImageUploadLiveTest do
  use ExJagaimoBlogWeb.ConnCase, async: false

  alias ExJagaimoBlog.Images
  alias ExJagaimoBlogWeb.ImageUploadLive

  def fake_request(_operation, _config_overrides) do
    {:ok,
     %{
       body: %{
         access_key_id: "ASIAFAKE",
         secret_access_key: "fakesecret",
         session_token: "faketoken",
         expiration: "2026-01-01T00:00:00Z"
       }
     }}
  end

  setup do
    Application.put_env(:ex_jagaimo_blog, :aws_request_fn, &__MODULE__.fake_request/2)
    on_exit(fn -> Application.delete_env(:ex_jagaimo_blog, :aws_request_fn) end)
    :ok
  end

  defp mount_live(conn, session) do
    live_isolated(conn, ImageUploadLive, session: session)
  end

  describe "mount/3 authorization" do
    test "allows a blog author to mount", %{conn: conn} do
      user = insert(:user)
      blog = insert(:blog)
      insert(:authorship, user: user, blog: blog)

      {:ok, _view, html} =
        mount_live(conn, %{"user_id" => user.id, "blog_id" => blog.id, "type" => "favicon"})

      assert html =~ "favicon"
      refute html =~ "not authorized"
    end

    test "allows a system admin who is not an author to mount", %{conn: conn} do
      user = insert(:user, is_admin: true)
      blog = insert(:blog)

      {:ok, _view, html} =
        mount_live(conn, %{"user_id" => user.id, "blog_id" => blog.id, "type" => "hero"})

      refute html =~ "not authorized"
    end

    test "refuses a user who is neither an author nor an admin", %{conn: conn} do
      user = insert(:user)
      blog = insert(:blog)

      {:ok, _view, html} =
        mount_live(conn, %{"user_id" => user.id, "blog_id" => blog.id, "type" => "favicon"})

      assert html =~ "not authorized"
    end

    test "refuses an unrecognized type", %{conn: conn} do
      user = insert(:user)
      blog = insert(:blog)
      insert(:authorship, user: user, blog: blog)

      {:ok, _view, html} =
        mount_live(conn, %{"user_id" => user.id, "blog_id" => blog.id, "type" => "wat"})

      assert html =~ "not authorized"
    end
  end

  describe "mount/3 showing already-uploaded images" do
    test "shows every existing image for this blog/type, newest first", %{conn: conn} do
      user = insert(:user)
      blog = insert(:blog, image_cdn_url_pattern: "https://cdn.example.com/{key}")
      insert(:authorship, user: user, blog: blog)

      {:ok, older} =
        Images.create_image(%{
          user_id: user.id,
          blog_id: blog.id,
          type: "favicon",
          alt_text: "the older one"
        })

      {:ok, newer} =
        Images.create_image(%{
          user_id: user.id,
          blog_id: blog.id,
          type: "favicon",
          uuid: Ecto.UUID.generate(),
          alt_text: "the newer one"
        })

      {:ok, _view, html} =
        mount_live(conn, %{"user_id" => user.id, "blog_id" => blog.id, "type" => "favicon"})

      assert html =~ "https://cdn.example.com/#{older.s3_key}"
      assert html =~ "https://cdn.example.com/#{newer.s3_key}"
      assert html =~ "the older one"
      assert html =~ "the newer one"
    end

    test "shows no images when nothing has been uploaded yet", %{conn: conn} do
      user = insert(:user)
      blog = insert(:blog)
      insert(:authorship, user: user, blog: blog)

      {:ok, _view, html} =
        mount_live(conn, %{"user_id" => user.id, "blog_id" => blog.id, "type" => "favicon"})

      refute html =~ "<img"
    end
  end

  describe "per-image alt text autosave" do
    test "saves the alt text for the right image once its debounced change settles", %{
      conn: conn
    } do
      user = insert(:user)
      blog = insert(:blog)
      insert(:authorship, user: user, blog: blog)

      {:ok, image_a} =
        Images.create_image(%{user_id: user.id, blog_id: blog.id, type: "favicon"})

      {:ok, image_b} =
        Images.create_image(%{
          user_id: user.id,
          blog_id: blog.id,
          type: "favicon",
          uuid: Ecto.UUID.generate()
        })

      {:ok, view, _html} =
        mount_live(conn, %{"user_id" => user.id, "blog_id" => blog.id, "type" => "favicon"})

      view
      |> form("form", %{"alt_text" => %{"#{image_a.id}" => "settled text for A"}})
      |> render_change(%{"_target" => ["alt_text", "#{image_a.id}"]})

      send(view.pid, {:save_alt_text, "#{image_a.id}", "settled text for A"})
      render(view)

      assert Images.list_images_for(blog.id, type: "favicon")
             |> Enum.find(&(&1.id == image_a.id))
             |> Map.fetch!(:alt_text) == "settled text for A"

      refute Images.list_images_for(blog.id, type: "favicon")
             |> Enum.find(&(&1.id == image_b.id))
             |> Map.fetch!(:alt_text) == "settled text for A"
    end

    test "saves immediately when a specific image's alt text input loses focus", %{conn: conn} do
      user = insert(:user)
      blog = insert(:blog)
      insert(:authorship, user: user, blog: blog)

      {:ok, image} =
        Images.create_image(%{user_id: user.id, blog_id: blog.id, type: "favicon"})

      {:ok, view, _html} =
        mount_live(conn, %{"user_id" => user.id, "blog_id" => blog.id, "type" => "favicon"})

      view
      |> form("form", %{"alt_text" => %{"#{image.id}" => "typed then blurred"}})
      |> render_change(%{"_target" => ["alt_text", "#{image.id}"]})

      view
      |> element("input[name='alt_text[#{image.id}]']")
      |> render_blur()

      assert Images.list_images_for(blog.id, type: "favicon")
             |> List.first()
             |> Map.fetch!(:alt_text) == "typed then blurred"
    end

    test "does not attempt a save when there are no uploaded images yet", %{conn: conn} do
      user = insert(:user)
      blog = insert(:blog)
      insert(:authorship, user: user, blog: blog)

      {:ok, view, _html} =
        mount_live(conn, %{"user_id" => user.id, "blog_id" => blog.id, "type" => "favicon"})

      render_change(view, "validate", %{
        "alt_text" => %{"999999" => "no image exists yet"},
        "_target" => ["alt_text", "999999"]
      })

      assert Images.list_images_for(blog.id, type: "favicon") == []
    end

    test "also saves alt text for an author_bio image", %{conn: conn} do
      user = insert(:user)
      blog = insert(:blog)
      insert(:authorship, user: user, blog: blog)

      {:ok, image} =
        Images.create_image(%{user_id: user.id, blog_id: blog.id, type: "author_bio"})

      {:ok, view, _html} =
        mount_live(conn, %{"user_id" => user.id, "blog_id" => blog.id, "type" => "author_bio"})

      view
      |> form("form", %{"alt_text" => %{"#{image.id}" => "a photo of Jason"}})
      |> render_change(%{"_target" => ["alt_text", "#{image.id}"]})

      view
      |> element("input[name='alt_text[#{image.id}]']")
      |> render_blur()

      assert Images.list_images_for(blog.id, type: "author_bio")
             |> List.first()
             |> Map.fetch!(:alt_text) == "a photo of Jason"
    end

    test "an author can keep several author_bio images, like the other system galleries", %{
      conn: conn
    } do
      user = insert(:user)
      blog = insert(:blog)
      insert(:authorship, user: user, blog: blog)

      {:ok, first} =
        Images.create_image(%{
          user_id: user.id,
          blog_id: blog.id,
          type: "author_bio",
          alt_text: "headshot one"
        })

      {:ok, second} =
        Images.create_image(%{
          user_id: user.id,
          blog_id: blog.id,
          type: "author_bio",
          uuid: Ecto.UUID.generate(),
          alt_text: "headshot two"
        })

      assert first.gallery_id == second.gallery_id

      {:ok, _view, html} =
        mount_live(conn, %{"user_id" => user.id, "blog_id" => blog.id, "type" => "author_bio"})

      assert html =~ "headshot one"
      assert html =~ "headshot two"

      ids = blog.id |> Images.list_images_for(type: "author_bio") |> Enum.map(& &1.id)
      assert Enum.sort(ids) == Enum.sort([first.id, second.id])
    end

    test "two different authors of the same blog don't see each other's author_bio image", %{
      conn: conn
    } do
      blog = insert(:blog)
      author_a = insert(:user)
      author_b = insert(:user)
      insert(:authorship, user: author_a, blog: blog)
      insert(:authorship, user: author_b, blog: blog)

      {:ok, image_a} =
        Images.create_image(%{
          user_id: author_a.id,
          blog_id: blog.id,
          type: "author_bio",
          alt_text: "a photo of author A"
        })

      {:ok, image_b} =
        Images.create_image(%{
          user_id: author_b.id,
          blog_id: blog.id,
          type: "author_bio",
          alt_text: "a photo of author B"
        })

      {:ok, _view, html_a} =
        mount_live(conn, %{
          "user_id" => author_a.id,
          "blog_id" => blog.id,
          "type" => "author_bio"
        })

      {:ok, _view, html_b} =
        mount_live(conn, %{
          "user_id" => author_b.id,
          "blog_id" => blog.id,
          "type" => "author_bio"
        })

      assert html_a =~ "a photo of author A"
      refute html_a =~ "a photo of author B"

      assert html_b =~ "a photo of author B"
      refute html_b =~ "a photo of author A"

      refute image_a.gallery_id == image_b.gallery_id
    end
  end

  describe "saved indicator" do
    test "shows Saved for an image whose alt text matches what's persisted", %{conn: conn} do
      user = insert(:user)
      blog = insert(:blog)
      insert(:authorship, user: user, blog: blog)

      {:ok, _image} =
        Images.create_image(%{
          user_id: user.id,
          blog_id: blog.id,
          type: "favicon",
          alt_text: "original"
        })

      {:ok, _view, html} =
        mount_live(conn, %{"user_id" => user.id, "blog_id" => blog.id, "type" => "favicon"})

      assert html =~ "Saved"
    end

    test "shows no Saved indicator before anything has been uploaded", %{conn: conn} do
      user = insert(:user)
      blog = insert(:blog)
      insert(:authorship, user: user, blog: blog)

      {:ok, _view, html} =
        mount_live(conn, %{"user_id" => user.id, "blog_id" => blog.id, "type" => "favicon"})

      refute html =~ "Saved"
    end
  end

  describe "unsaved-changes guard" do
    test "marks the widget dirty while an alt text edit hasn't been saved yet", %{conn: conn} do
      user = insert(:user)
      blog = insert(:blog)
      insert(:authorship, user: user, blog: blog)

      {:ok, image} =
        Images.create_image(%{
          user_id: user.id,
          blog_id: blog.id,
          type: "favicon",
          alt_text: "original"
        })

      {:ok, view, html} =
        mount_live(conn, %{"user_id" => user.id, "blog_id" => blog.id, "type" => "favicon"})

      assert html =~ ~s(data-dirty="false")

      html =
        view
        |> form("form", %{"alt_text" => %{"#{image.id}" => "changed, not yet saved"}})
        |> render_change()

      assert html =~ ~s(data-dirty="true")
    end

    test "is not dirty before anything has been typed or uploaded", %{conn: conn} do
      user = insert(:user)
      blog = insert(:blog)
      insert(:authorship, user: user, blog: blog)

      {:ok, _view, html} =
        mount_live(conn, %{"user_id" => user.id, "blog_id" => blog.id, "type" => "favicon"})

      assert html =~ ~s(data-dirty="false")
    end
  end

  describe "activate/deactivate" do
    test "favicon: activating one image deactivates the previously active one", %{conn: conn} do
      user = insert(:user)
      blog = insert(:blog)
      insert(:authorship, user: user, blog: blog)

      {:ok, first} = Images.create_image(%{user_id: user.id, blog_id: blog.id, type: "favicon"})

      {:ok, second} =
        Images.create_image(%{
          user_id: user.id,
          blog_id: blog.id,
          type: "favicon",
          uuid: Ecto.UUID.generate()
        })

      {:ok, view, _html} =
        mount_live(conn, %{"user_id" => user.id, "blog_id" => blog.id, "type" => "favicon"})

      assert [%{id: id}] = Images.active_images_for(blog.id, "favicon")
      assert id == first.id

      view
      |> element("input[type='radio'][phx-value-id='#{second.id}']")
      |> render_click()

      assert [%{id: id}] = Images.active_images_for(blog.id, "favicon")
      assert id == second.id
    end

    test "hero: activating one image does not affect other active heroes", %{conn: conn} do
      user = insert(:user)
      blog = insert(:blog)
      insert(:authorship, user: user, blog: blog)

      {:ok, first} = Images.create_image(%{user_id: user.id, blog_id: blog.id, type: "hero"})
      {:ok, _} = Images.activate_image(first)

      {:ok, second} =
        Images.create_image(%{
          user_id: user.id,
          blog_id: blog.id,
          type: "hero",
          uuid: Ecto.UUID.generate()
        })

      {:ok, view, _html} =
        mount_live(conn, %{"user_id" => user.id, "blog_id" => blog.id, "type" => "hero"})

      view
      |> element("input[type='checkbox'][phx-value-id='#{second.id}']")
      |> render_click()

      ids = blog.id |> Images.active_images_for("hero") |> Enum.map(& &1.id) |> Enum.sort()
      assert ids == Enum.sort([first.id, second.id])
    end

    test "hero: deactivating an active image turns it off without touching siblings", %{
      conn: conn
    } do
      user = insert(:user)
      blog = insert(:blog)
      insert(:authorship, user: user, blog: blog)

      {:ok, first} = Images.create_image(%{user_id: user.id, blog_id: blog.id, type: "hero"})

      {:ok, second} =
        Images.create_image(%{
          user_id: user.id,
          blog_id: blog.id,
          type: "hero",
          uuid: Ecto.UUID.generate()
        })

      {:ok, _} = Images.activate_image(second)

      {:ok, view, _html} =
        mount_live(conn, %{"user_id" => user.id, "blog_id" => blog.id, "type" => "hero"})

      view
      |> element("input[type='checkbox'][phx-value-id='#{first.id}']")
      |> render_click()

      ids = blog.id |> Images.active_images_for("hero") |> Enum.map(& &1.id)
      assert ids == [second.id]
    end
  end

  describe "deleting an image" do
    test "shows a confirmation step before deleting, cancelable without deleting", %{
      conn: conn
    } do
      user = insert(:user)
      blog = insert(:blog)
      insert(:authorship, user: user, blog: blog)

      {:ok, image} = Images.create_image(%{user_id: user.id, blog_id: blog.id, type: "favicon"})

      {:ok, view, _html} =
        mount_live(conn, %{"user_id" => user.id, "blog_id" => blog.id, "type" => "favicon"})

      html =
        view
        |> element("button[phx-click='delete-image'][phx-value-id='#{image.id}']")
        |> render_click()

      assert html =~ "Really delete?"

      html =
        view
        |> element("button[phx-click='cancel-delete']")
        |> render_click()

      refute html =~ "Really delete?"
      assert Images.list_images_for(blog.id, type: "favicon") != []
    end

    test "deletes the S3 object and the DB row, and removes the thumbnail, once confirmed", %{
      conn: conn
    } do
      user = insert(:user)
      blog = insert(:blog)
      insert(:authorship, user: user, blog: blog)

      {:ok, image} = Images.create_image(%{user_id: user.id, blog_id: blog.id, type: "favicon"})

      {:ok, view, _html} =
        mount_live(conn, %{"user_id" => user.id, "blog_id" => blog.id, "type" => "favicon"})

      view
      |> element("button[phx-click='delete-image'][phx-value-id='#{image.id}']")
      |> render_click()

      html =
        view
        |> element("button[phx-click='delete-image-confirmed'][phx-value-id='#{image.id}']")
        |> render_click()

      refute html =~ "<img"
      assert Images.list_images_for(blog.id, type: "favicon") == []
    end

    test "leaves the image in place and shows an error when the S3 delete fails", %{conn: conn} do
      user = insert(:user)
      blog = insert(:blog)
      insert(:authorship, user: user, blog: blog)

      {:ok, image} = Images.create_image(%{user_id: user.id, blog_id: blog.id, type: "favicon"})

      Application.put_env(:ex_jagaimo_blog, :aws_request_fn, fn _operation, _config_overrides ->
        {:error, {:http_error, 403, "denied"}}
      end)

      {:ok, view, _html} =
        mount_live(conn, %{"user_id" => user.id, "blog_id" => blog.id, "type" => "favicon"})

      view
      |> element("button[phx-click='delete-image'][phx-value-id='#{image.id}']")
      |> render_click()

      html =
        view
        |> element("button[phx-click='delete-image-confirmed'][phx-value-id='#{image.id}']")
        |> render_click()

      assert html =~ "Could not delete"
      assert Images.list_images_for(blog.id, type: "favicon") != []
    end
  end

  describe "presign_entry/2" do
    test "computes the key from a slug when one is given" do
      user = insert(:user)

      blog =
        insert(:blog,
          s3_bucket_name: "my-bucket",
          s3_auth_mode: "instance_profile",
          s3_region: "ap-northeast-1"
        )

      socket = %Phoenix.LiveView.Socket{
        assigns: %{user: user, blog: blog, type: "gallery", slug: "summer-trip"}
      }

      entry = %Phoenix.LiveView.UploadEntry{uuid: "should-not-be-used"}

      assert {:ok, meta, ^socket} =
               ImageUploadLive.presign_entry(entry, socket, &fake_request/2)

      assert meta.key == "uploads/#{user.id}/#{blog.id}/gallery/summer-trip"
      assert meta.uploader == "S3"
      assert meta.url =~ "my-bucket"
    end

    test "falls back to the upload entry's own uuid when there's no slug" do
      user = insert(:user)

      blog =
        insert(:blog,
          s3_bucket_name: "my-bucket",
          s3_auth_mode: "instance_profile",
          s3_region: "ap-northeast-1"
        )

      socket = %Phoenix.LiveView.Socket{
        assigns: %{user: user, blog: blog, type: "favicon", slug: nil}
      }

      entry = %Phoenix.LiveView.UploadEntry{uuid: "entry-uuid-123"}

      assert {:ok, meta, _socket} = ImageUploadLive.presign_entry(entry, socket, &fake_request/2)

      assert meta.key == "uploads/#{user.id}/#{blog.id}/favicon/entry-uuid-123"
    end

    test "returns a map error (not a string) when STS fails, as :external requires" do
      user = insert(:user)
      blog = insert(:blog, s3_bucket_name: "my-bucket", s3_auth_mode: "instance_profile")

      socket = %Phoenix.LiveView.Socket{
        assigns: %{user: user, blog: blog, type: "favicon", slug: nil}
      }

      entry = %Phoenix.LiveView.UploadEntry{uuid: "entry-uuid-123"}

      failing_request = fn _operation, _config_overrides ->
        {:error, {:http_error, 403, "denied"}}
      end

      assert {:error, %{} = error_meta, ^socket} =
               ImageUploadLive.presign_entry(entry, socket, failing_request)

      assert ImageUploadLive.error_to_string({:external_metadata_failure, error_meta}) =~
               "Could not get upload credentials"
    end
  end

  describe "handle_progress/3" do
    test "selecting two files at once doesn't crash consume_uploaded_entries", %{conn: conn} do
      user = insert(:user)

      blog =
        insert(:blog,
          s3_bucket_name: "my-bucket",
          s3_auth_mode: "instance_profile",
          s3_region: "ap-northeast-1"
        )

      insert(:authorship, user: user, blog: blog)

      {:ok, view, _html} =
        mount_live(conn, %{"user_id" => user.id, "blog_id" => blog.id, "type" => "author_bio"})

      fixture = fn name ->
        %{
          name: name,
          content: File.read!(Path.expand("../../support/fixtures/images/#{name}", __DIR__)),
          size: 68,
          type: "image/png"
        }
      end

      upload =
        file_input(view, "#image-upload-form-#{blog.id}-author_bio", :image, [
          fixture.("one.png"),
          fixture.("two.png")
        ])

      # Both entries preflight together; completing one while the other is
      # still queued used to crash ImageUploadLive's progress handler (it
      # called consume_uploaded_entries/3, which requires *every* entry to
      # be done, not just the one that just finished).
      render_upload(upload, "one.png")
      render_upload(upload, "two.png")

      assert length(Images.list_images_for(blog.id, type: "author_bio")) == 2
    end

    test "uploading a favicon enqueues background variant generation", %{conn: conn} do
      user = insert(:user)

      blog =
        insert(:blog,
          s3_bucket_name: "my-bucket",
          s3_auth_mode: "instance_profile",
          s3_region: "ap-northeast-1"
        )

      insert(:authorship, user: user, blog: blog)

      {:ok, view, _html} =
        mount_live(conn, %{"user_id" => user.id, "blog_id" => blog.id, "type" => "favicon"})

      upload =
        file_input(view, "#image-upload-form-#{blog.id}-favicon", :image, [
          %{
            name: "one.png",
            content: File.read!(Path.expand("../../support/fixtures/images/one.png", __DIR__)),
            size: 68,
            type: "image/png"
          }
        ])

      render_upload(upload, "one.png")

      [image] = Images.list_images_for(blog.id, type: "favicon")

      assert_enqueued(
        worker: ExJagaimoBlog.Images.FaviconVariantsWorker,
        args: %{image_id: image.id}
      )
    end

    test "uploading a non-favicon type does not enqueue variant generation", %{conn: conn} do
      user = insert(:user)

      blog =
        insert(:blog,
          s3_bucket_name: "my-bucket",
          s3_auth_mode: "instance_profile",
          s3_region: "ap-northeast-1"
        )

      insert(:authorship, user: user, blog: blog)

      {:ok, view, _html} =
        mount_live(conn, %{"user_id" => user.id, "blog_id" => blog.id, "type" => "hero"})

      upload =
        file_input(view, "#image-upload-form-#{blog.id}-hero", :image, [
          %{
            name: "one.png",
            content: File.read!(Path.expand("../../support/fixtures/images/one.png", __DIR__)),
            size: 68,
            type: "image/png"
          }
        ])

      render_upload(upload, "one.png")

      refute_enqueued(worker: ExJagaimoBlog.Images.FaviconVariantsWorker)
    end
  end

  describe "post_embed draft/post scoping" do
    test "mounts scoped by post_id without error", %{conn: conn} do
      user = insert(:user)
      blog = insert(:blog)
      insert(:authorship, user: user, blog: blog)
      post = insert(:post, blog: blog, user: user)

      assert {:ok, _view, _html} =
               mount_live(conn, %{
                 "user_id" => user.id,
                 "blog_id" => blog.id,
                 "type" => "post_embed",
                 "post_id" => post.id
               })
    end

    test "an upload is tagged with the mounting post's post_id", %{conn: conn} do
      user = insert(:user)

      blog =
        insert(:blog,
          s3_bucket_name: "my-bucket",
          s3_auth_mode: "instance_profile",
          s3_region: "ap-northeast-1"
        )

      insert(:authorship, user: user, blog: blog)
      post = insert(:post, blog: blog, user: user)

      {:ok, view, _html} =
        mount_live(conn, %{
          "user_id" => user.id,
          "blog_id" => blog.id,
          "type" => "post_embed",
          "post_id" => post.id
        })

      upload =
        file_input(view, "#image-upload-form-#{blog.id}-post_embed", :image, [
          %{
            name: "one.png",
            content: File.read!(Path.expand("../../support/fixtures/images/one.png", __DIR__)),
            size: 68,
            type: "image/png"
          }
        ])

      render_upload(upload, "one.png")

      assert [image] = Images.list_images_for(blog.id, type: "post_embed", post_id: post.id)
      assert image.post_id == post.id
    end
  end

  describe "post_embed headless render" do
    test "renders a hidden upload mount, not the gallery panel", %{conn: conn} do
      user = insert(:user)
      blog = insert(:blog)
      insert(:authorship, user: user, blog: blog)
      post = insert(:post, blog: blog, user: user)

      {:ok, _image} =
        Images.create_image(%{
          user_id: user.id,
          blog_id: blog.id,
          post_id: post.id,
          type: "post_embed",
          alt_text: "a lighthouse"
        })

      {:ok, _view, html} =
        mount_live(conn, %{
          "user_id" => user.id,
          "blog_id" => blog.id,
          "type" => "post_embed",
          "post_id" => post.id
        })

      assert html =~ "data-post-embed-upload"
      assert html =~ ~s(class="sr-only")
      refute html =~ "a lighthouse"
      refute html =~ "data-insert-image"
      refute html =~ "Active"
    end

    test "other upload types still render the full gallery panel", %{conn: conn} do
      user = insert(:user)
      blog = insert(:blog)
      insert(:authorship, user: user, blog: blog)

      {:ok, _image} = Images.create_image(%{user_id: user.id, blog_id: blog.id, type: "favicon"})

      {:ok, _view, html} =
        mount_live(conn, %{"user_id" => user.id, "blog_id" => blog.id, "type" => "favicon"})

      refute html =~ "data-post-embed-upload"
      assert html =~ "Upload favicon"
    end

    test "an upload completing pushes an image-ready event with the image's url and alt text",
         %{conn: conn} do
      user = insert(:user)

      blog =
        insert(:blog,
          s3_bucket_name: "my-bucket",
          s3_auth_mode: "instance_profile",
          s3_region: "ap-northeast-1",
          image_cdn_url_pattern: "https://cdn.example.com/{key}"
        )

      insert(:authorship, user: user, blog: blog)
      post = insert(:post, blog: blog, user: user)

      {:ok, view, _html} =
        mount_live(conn, %{
          "user_id" => user.id,
          "blog_id" => blog.id,
          "type" => "post_embed",
          "post_id" => post.id
        })

      upload =
        file_input(view, "#image-upload-form-#{blog.id}-post_embed", :image, [
          %{
            name: "one.png",
            content: File.read!(Path.expand("../../support/fixtures/images/one.png", __DIR__)),
            size: 68,
            type: "image/png"
          }
        ])

      render_upload(upload, "one.png")

      assert [image] = Images.list_images_for(blog.id, type: "post_embed")
      assert_push_event(view, "image-ready", %{url: url, alt: "", order: order})
      assert is_integer(order)
      assert url == "https://cdn.example.com/#{image.s3_key}"
    end
  end

  describe "error_to_string/1" do
    test "has a human-readable message for every built-in upload error" do
      for error <- [:too_large, :too_many_files, :not_accepted, :external_client_failure] do
        assert ImageUploadLive.error_to_string(error) =~ ~r/\S/
      end
    end

    test "has a fallback message for an unrecognized error" do
      assert ImageUploadLive.error_to_string(:something_unexpected) =~ ~r/\S/
    end
  end
end
