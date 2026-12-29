defmodule ExJagaimoBlogWeb.ImageUploadLiveTest do
  use ExJagaimoBlogWeb.ConnCase, async: true

  alias ExJagaimoBlogWeb.ImageUploadLive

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

  describe "mount/3 preview of an already-uploaded image" do
    test "shows the existing image for this blog/type, if one was already uploaded", %{
      conn: conn
    } do
      user = insert(:user)
      blog = insert(:blog, image_cdn_url_pattern: "https://cdn.example.com/{key}")
      insert(:authorship, user: user, blog: blog)

      {:ok, image} =
        ExJagaimoBlog.Images.create_image(%{
          user_id: user.id,
          blog_id: blog.id,
          type: "favicon",
          alt_text: "a lovely favicon"
        })

      {:ok, _view, html} =
        mount_live(conn, %{"user_id" => user.id, "blog_id" => blog.id, "type" => "favicon"})

      assert html =~ "https://cdn.example.com/#{image.s3_key}"
      assert html =~ "a lovely favicon"
    end

    test "shows no preview when nothing has been uploaded yet", %{conn: conn} do
      user = insert(:user)
      blog = insert(:blog)
      insert(:authorship, user: user, blog: blog)

      {:ok, _view, html} =
        mount_live(conn, %{"user_id" => user.id, "blog_id" => blog.id, "type" => "favicon"})

      refute html =~ "<img"
    end
  end

  describe "mount/3 alt text pre-population" do
    test "pre-fills the alt text input from the already-uploaded image", %{conn: conn} do
      user = insert(:user)
      blog = insert(:blog)
      insert(:authorship, user: user, blog: blog)

      {:ok, _image} =
        ExJagaimoBlog.Images.create_image(%{
          user_id: user.id,
          blog_id: blog.id,
          type: "favicon",
          alt_text: "already saved alt text"
        })

      {:ok, _view, html} =
        mount_live(conn, %{"user_id" => user.id, "blog_id" => blog.id, "type" => "favicon"})

      assert html =~ "already saved alt text"
    end
  end

  describe "alt text autosave" do
    test "saves the alt text once the debounced change settles", %{conn: conn} do
      user = insert(:user)
      blog = insert(:blog)
      insert(:authorship, user: user, blog: blog)

      {:ok, image} =
        ExJagaimoBlog.Images.create_image(%{user_id: user.id, blog_id: blog.id, type: "favicon"})

      {:ok, view, _html} =
        mount_live(conn, %{"user_id" => user.id, "blog_id" => blog.id, "type" => "favicon"})

      view
      |> form("form", %{alt_text: "a settled description"})
      |> render_change(%{"_target" => ["alt_text"]})

      send(view.pid, {:save_alt_text, "a settled description"})
      render(view)

      assert ExJagaimoBlog.Images.list_images_for(blog.id, type: "favicon")
             |> List.first()
             |> Map.fetch!(:alt_text) == "a settled description"

      refute image.alt_text == "a settled description"
    end

    test "saves the alt text immediately when the field loses focus", %{conn: conn} do
      user = insert(:user)
      blog = insert(:blog)
      insert(:authorship, user: user, blog: blog)

      {:ok, _image} =
        ExJagaimoBlog.Images.create_image(%{user_id: user.id, blog_id: blog.id, type: "favicon"})

      {:ok, view, _html} =
        mount_live(conn, %{"user_id" => user.id, "blog_id" => blog.id, "type" => "favicon"})

      view
      |> form("form", %{alt_text: "typed then blurred"})
      |> render_change(%{"_target" => ["alt_text"]})

      view |> element("input[name='alt_text']") |> render_blur()

      assert ExJagaimoBlog.Images.list_images_for(blog.id, type: "favicon")
             |> List.first()
             |> Map.fetch!(:alt_text) == "typed then blurred"
    end

    test "does not attempt a save when there is no uploaded image yet", %{conn: conn} do
      user = insert(:user)
      blog = insert(:blog)
      insert(:authorship, user: user, blog: blog)

      {:ok, view, _html} =
        mount_live(conn, %{"user_id" => user.id, "blog_id" => blog.id, "type" => "favicon"})

      view
      |> form("form", %{alt_text: "no image exists yet"})
      |> render_change(%{"_target" => ["alt_text"]})

      view |> element("input[name='alt_text']") |> render_blur()

      assert ExJagaimoBlog.Images.list_images_for(blog.id, type: "favicon") == []
    end
  end

  describe "saved indicator" do
    test "shows Saved once the image is uploaded and alt text matches what's persisted", %{
      conn: conn
    } do
      user = insert(:user)
      blog = insert(:blog)
      insert(:authorship, user: user, blog: blog)

      {:ok, _image} =
        ExJagaimoBlog.Images.create_image(%{
          user_id: user.id,
          blog_id: blog.id,
          type: "favicon",
          alt_text: "original"
        })

      {:ok, view, html} =
        mount_live(conn, %{"user_id" => user.id, "blog_id" => blog.id, "type" => "favicon"})

      assert html =~ "Saved"

      html =
        view
        |> form("form", %{alt_text: "changed, not yet saved"})
        |> render_change()

      refute html =~ "Saved"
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

      {:ok, _image} =
        ExJagaimoBlog.Images.create_image(%{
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
        |> form("form", %{alt_text: "changed, not yet saved"})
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

      fake_request = fn _operation, _config_overrides ->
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

      assert {:ok, meta, ^socket} =
               ImageUploadLive.presign_entry(entry, socket, fake_request)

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

      fake_request = fn _operation, _config_overrides ->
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

      assert {:ok, meta, _socket} = ImageUploadLive.presign_entry(entry, socket, fake_request)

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
