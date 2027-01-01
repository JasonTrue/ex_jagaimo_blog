defmodule ExJagaimoBlogWeb.ManifestControllerTest do
  use ExJagaimoBlogWeb.ConnCase

  alias ExJagaimoBlog.Images

  test "responds with a manifest+json content type", %{conn: conn} do
    insert(:blog, host: "foo.com")

    conn =
      conn
      |> Map.put(:host, "foo.com")
      |> get("/manifest.webmanifest")

    assert conn.status == 200
    assert get_resp_header(conn, "content-type") == ["application/manifest+json; charset=utf-8"]
  end

  test "names the active blog", %{conn: conn} do
    _blog = insert(:blog, host: "foo.com", name: "Foo's Blog")

    conn =
      conn
      |> Map.put(:host, "foo.com")
      |> get("/manifest.webmanifest")

    manifest = Jason.decode!(conn.resp_body)
    assert manifest["name"] == "Foo's Blog"
    assert manifest["icons"] == []
  end

  test "lists the active favicon's 192/512 variant urls once they're generated", %{conn: conn} do
    user = insert(:user)
    blog = insert(:blog, host: "foo.com", image_cdn_url_pattern: "https://cdn.example.com/{key}")

    {:ok, image} =
      Images.create_image(%{user_id: user.id, blog_id: blog.id, type: "favicon"})

    {:ok, image} =
      Images.put_variants(image, %{
        "192" => Images.variant_key(image, 192),
        "512" => Images.variant_key(image, 512)
      })

    conn =
      conn
      |> Map.put(:host, "foo.com")
      |> get("/manifest.webmanifest")

    manifest = Jason.decode!(conn.resp_body)

    assert manifest["icons"] == [
             %{
               "src" => Images.variant_url(image, blog, 192),
               "sizes" => "192x192",
               "type" => "image/png"
             },
             %{
               "src" => Images.variant_url(image, blog, 512),
               "sizes" => "512x512",
               "type" => "image/png"
             }
           ]
  end

  test "responds with an empty-icons manifest when there's no active blog for this host", %{
    conn: conn
  } do
    conn =
      conn
      |> Map.put(:host, "unconfigured.example.com")
      |> get("/manifest.webmanifest")

    assert conn.status == 200
    manifest = Jason.decode!(conn.resp_body)
    assert manifest["icons"] == []
  end
end
