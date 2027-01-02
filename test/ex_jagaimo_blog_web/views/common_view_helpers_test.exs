defmodule ExJagaimoBlogWeb.CommonViewHelpersTest do
  use ExJagaimoBlogWeb.ConnCase, async: true

  alias ExJagaimoBlog.Images
  alias ExJagaimoBlogWeb.CommonViewHelpers

  describe "story_html/2" do
    defp story(html, opts \\ []),
      do: html |> CommonViewHelpers.story_html(opts) |> Phoenix.HTML.safe_to_string()

    test "only adds lazy loading, and only after the first image" do
      html = ~s(<p>a<br/><img src="1"><IMG src="2" /><imgx>&lt;img&gt;\n<img\nsrc="3"></p>)

      assert story(html) ==
               ~s(<p>a<br/><img src="1"><IMG loading="lazy" src="2" /><imgx>&lt;img&gt;\n) <>
                 ~s(<img loading="lazy"\nsrc="3"></p>)
    end

    test "can include the first image, and keeps an image's own setting" do
      assert story(~s(<img src="1"><img src="2" loading="eager">), lazy_first: true) ==
               ~s(<img loading="lazy" src="1"><img src="2" loading="eager">)
    end

    test "offers the smaller copies of an image that has them" do
      srcsets = %{"/a" => "/a-640.webp 640w"}
      sizes = ~s( srcset="/a-640.webp 640w" sizes="(min-width: 768px\) 736px, 100vw")

      assert story(~s(<img src="/a"><img src="/b"><img src='/a' alt="">), srcsets: srcsets) ==
               ~s(<img#{sizes} src="/a"><img loading="lazy" src="/b">) <>
                 ~s(<img loading="lazy"#{sizes} src='/a' alt="">)

      own = ~s(<img srcset="/c 1x" src="/a">)
      assert story(own, srcsets: srcsets) == own
    end

    test "a blank story is blank", do: assert(story(nil) == "")
  end

  describe "random_active_hero_image/1" do
    test "returns nil when the conn has no active blog" do
      conn = build_conn()
      assert CommonViewHelpers.random_active_hero_image(conn) == nil
    end

    test "returns nil when the blog has no active hero images" do
      blog = insert(:blog)
      user = insert(:user)

      {:ok, hero} = Images.create_image(%{user_id: user.id, blog_id: blog.id, type: "hero"})
      {:ok, _hero} = Images.deactivate_image(hero)

      conn = build_conn() |> Plug.Conn.assign(:blog, blog)
      assert CommonViewHelpers.random_active_hero_image(conn) == nil
    end

    test "returns the active hero image when there is exactly one" do
      blog = insert(:blog)
      user = insert(:user)

      {:ok, hero} = Images.create_image(%{user_id: user.id, blog_id: blog.id, type: "hero"})

      conn = build_conn() |> Plug.Conn.assign(:blog, blog)
      assert %Images.Image{id: id} = CommonViewHelpers.random_active_hero_image(conn)
      assert id == hero.id
    end

    test "returns one of the active hero images when there are several" do
      blog = insert(:blog)
      user = insert(:user)

      {:ok, first} = Images.create_image(%{user_id: user.id, blog_id: blog.id, type: "hero"})

      {:ok, second} =
        Images.create_image(%{
          user_id: user.id,
          blog_id: blog.id,
          type: "hero",
          uuid: Ecto.UUID.generate()
        })

      {:ok, _second} = Images.activate_image(second)

      conn = build_conn() |> Plug.Conn.assign(:blog, blog)
      assert %Images.Image{id: id} = CommonViewHelpers.random_active_hero_image(conn)
      assert id in [first.id, second.id]
    end
  end

  describe "hero_image_url/2" do
    test "builds the public url for a hero image on the conn's active blog" do
      blog = insert(:blog, image_cdn_url_pattern: "https://cdn.example.com/{key}")
      user = insert(:user)

      {:ok, hero} = Images.create_image(%{user_id: user.id, blog_id: blog.id, type: "hero"})

      conn = build_conn() |> Plug.Conn.assign(:blog, blog)

      assert CommonViewHelpers.hero_image_url(conn, hero) ==
               "https://cdn.example.com/#{hero.s3_key}"
    end
  end

  describe "active_favicon_image/1" do
    test "returns nil when the conn has no active blog" do
      conn = build_conn()
      assert CommonViewHelpers.active_favicon_image(conn) == nil
    end

    test "returns nil when the blog has no active favicon" do
      blog = insert(:blog)
      conn = build_conn() |> Plug.Conn.assign(:blog, blog)
      assert CommonViewHelpers.active_favicon_image(conn) == nil
    end

    test "returns nil when the blog's favicon has been deactivated" do
      blog = insert(:blog)
      user = insert(:user)

      {:ok, favicon} = Images.create_image(%{user_id: user.id, blog_id: blog.id, type: "favicon"})
      {:ok, _favicon} = Images.deactivate_image(favicon)

      conn = build_conn() |> Plug.Conn.assign(:blog, blog)
      assert CommonViewHelpers.active_favicon_image(conn) == nil
    end

    test "returns the blog's active favicon image" do
      blog = insert(:blog)
      user = insert(:user)

      {:ok, favicon} = Images.create_image(%{user_id: user.id, blog_id: blog.id, type: "favicon"})

      conn = build_conn() |> Plug.Conn.assign(:blog, blog)
      assert %Images.Image{id: id} = CommonViewHelpers.active_favicon_image(conn)
      assert id == favicon.id
    end
  end

  describe "favicon_url/2" do
    test "builds the public url for a favicon image on the conn's active blog" do
      blog = insert(:blog, image_cdn_url_pattern: "https://cdn.example.com/{key}")
      user = insert(:user)

      {:ok, favicon} = Images.create_image(%{user_id: user.id, blog_id: blog.id, type: "favicon"})

      conn = build_conn() |> Plug.Conn.assign(:blog, blog)

      assert CommonViewHelpers.favicon_url(conn, favicon) ==
               "https://cdn.example.com/#{favicon.s3_key}"
    end
  end
end
