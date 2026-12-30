defmodule ExJagaimoBlogWeb.Helpers.BlogHelperTest do
  use ExJagaimoBlog.DataCase

  alias ExJagaimoBlogWeb.Helpers.BlogHelper
  alias ExJagaimoBlog.Blogs.Blog

  @moduletag :capture_log

  doctest BlogHelper

  test "module exists" do
    assert is_list(BlogHelper.module_info())
  end

  describe "title construction" do
    test "Posts index with no blog and no date filters" do
      assert "Posts" == BlogHelper.posts_list_title(nil)
    end

    test "Posts index with no blog, nil params on date filters, and two filtered tags" do
      assert "Posts" ==
               BlogHelper.posts_list_title(nil, date: %{year: nil, month: nil, day: nil})
    end

    test "Posts index with no blog, August 2020 date filters, and two filtered tags" do
      assert "August 23, 2020 posts" ==
               BlogHelper.posts_list_title(nil, date: %{year: 2020, month: 8, day: 23})
    end

    test "Posts index with no blog and August 23, 2020 date filters" do
      assert "August 2020 posts tagged \"Foo\", \"Bar\"" ==
               BlogHelper.posts_list_title(
                 nil,
                 date: %{year: 2020, month: 8},
                 tags: ["Foo", "Bar"]
               )
    end

    @blog %Blog{id: 1, name: "My Blog"}
    test "Posts index with Named blog and no date filters" do
      assert "Posts: My Blog" == BlogHelper.posts_list_title(@blog)
    end

    test "Posts index with Named blog, nil params on date filters, and two filtered tags" do
      assert "Posts: My Blog" ==
               BlogHelper.posts_list_title(@blog, date: %{year: nil, month: nil, day: nil})
    end

    test "Posts index with Named blog, August 2020 date filters, and two filtered tags" do
      assert "August 23, 2020 posts: My Blog" ==
               BlogHelper.posts_list_title(@blog, date: %{year: 2020, month: 8, day: 23})
    end

    test "Posts index with Named blog and August 23, 2020 date filters" do
      assert "August 2020 posts tagged \"Foo\", \"Bar\": My Blog" ==
               BlogHelper.posts_list_title(
                 @blog,
                 date: %{year: 2020, month: 8},
                 tags: ["Foo", "Bar"]
               )
    end
  end

  describe "email_uri/1" do
    test "uses the active blog's canonical host over https, regardless of supports_ssl" do
      conn =
        conn_with_blog(%Blog{host: "www.canonical-example.com", supports_ssl: false},
          request_host: "test.www.jagaimo.com"
        )

      assert BlogHelper.email_uri(conn) == %URI{
               scheme: "https",
               host: "www.canonical-example.com",
               port: 443
             }
    end

    test "uses https even when supports_ssl is nil" do
      conn =
        conn_with_blog(%Blog{host: "www.canonical-example.com", supports_ssl: nil},
          request_host: "test.www.jagaimo.com"
        )

      assert BlogHelper.email_uri(conn) == %URI{
               scheme: "https",
               host: "www.canonical-example.com",
               port: 443
             }
    end

    test "forces https when no blog is assigned and the request's host is not a localtest deployment, even if the request itself was plain http" do
      conn = Plug.Test.conn(:get, "http://no-blog-matches-this.example.com:8080/users/log-in")

      assert BlogHelper.email_uri(conn) == %URI{
               scheme: "https",
               host: "no-blog-matches-this.example.com",
               port: 443
             }
    end

    test "preserves the current request's own scheme/host/port when no blog is assigned on a localtest deployment" do
      conn = Plug.Test.conn(:get, "http://origin.www.jagaimo.com.localtest.me:4000/users/log-in")

      assert BlogHelper.email_uri(conn) == %URI{
               scheme: "http",
               host: "origin.www.jagaimo.com.localtest.me",
               port: 4000
             }
    end

    test "uses the blog's canonical host but keeps the request's own scheme/port on a localtest deployment" do
      conn =
        conn_with_blog(%Blog{host: "www.canonical-example.com", supports_ssl: false},
          request_host: "test.www.jagaimo.com.localtest.me",
          request_port: 4000
        )

      assert BlogHelper.email_uri(conn) == %URI{
               scheme: "http",
               host: "www.canonical-example.com",
               port: 4000
             }
    end

    defp conn_with_blog(%Blog{} = blog, opts) do
      host = Keyword.fetch!(opts, :request_host)
      port = Keyword.get(opts, :request_port, 443)
      scheme = if port == 443, do: "https", else: "http"

      :get
      |> Plug.Test.conn("#{scheme}://#{host}:#{port}/users/log-in")
      |> Plug.Conn.assign(:blog, blog)
    end
  end

  describe "valid_origin?/1" do
    test "allows an origin whose host matches a blog's host" do
      insert(:blog, host: "a-real-blog.example.com")

      assert BlogHelper.valid_origin?(%URI{host: "a-real-blog.example.com"})
    end

    test "allows an origin whose host matches a blog's host via a configured optional suffix" do
      insert(:blog, host: "a-real-blog.example.com")

      assert BlogHelper.valid_origin?(%URI{host: "a-real-blog.example.com.localtest.me"})
    end

    test "rejects an origin whose host matches no blog" do
      refute BlogHelper.valid_origin?(%URI{host: "not-a-real-blog.example.com"})
    end

    test "rejects an origin with no host" do
      refute BlogHelper.valid_origin?(%URI{host: nil})
    end
  end
end
