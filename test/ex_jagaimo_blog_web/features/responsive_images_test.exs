defmodule ExJagaimoBlogWeb.Features.ResponsiveImagesTest do
  use ExJagaimoBlogWeb.FeatureCase, async: true

  alias ExJagaimoBlog.Images

  for {width, file} <- [{390, "small.webp"}, {1000, "medium.webp"}] do
    @tag browser_context_opts: [viewport: %{width: width, height: 800}]
    test "a #{width}px screen loads #{file}", %{conn: conn} do
      blog = insert(:blog, host: "responsive-images-#{unquote(width)}.example.com")
      host = "#{blog.host}.localtest.me"

      {:ok, blog} =
        ExJagaimoBlog.Blogs.update_blog(blog, %{
          image_cdn_url_pattern: "http://#{host}:4002/photos"
        })

      post = insert(:post, blog: blog, slug: "photo", publish_at: ~U[2026-01-02 00:00:00Z])

      {:ok, image} =
        Images.create_image(%{
          user_id: post.user_id,
          blog_id: blog.id,
          post_id: post.id,
          type: "post_embed"
        })

      {:ok, image} =
        Images.put_variants(image, %{
          "640" => "small.webp",
          "1280" => "medium.webp",
          "1920" => "large.webp"
        })

      story = ~s(<p><img src="#{Images.public_url(image, blog)}" alt="Potatoes"></p>)
      {:ok, _} = ExJagaimoBlog.Blogs.update_post(post, %{"story" => story})

      conn
      |> visit("http://#{host}:4002/archive/2026/1/2/photo")
      |> assert_has("article img")
      |> evaluate(
        "document.querySelector('article img').currentSrc",
        &assert(&1 =~ unquote(file))
      )
    end
  end
end
