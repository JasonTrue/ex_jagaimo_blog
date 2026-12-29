defmodule ExJagaimoBlogWeb.Helpers.BlogHelperTest do
  use ExUnit.Case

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
    test "uses the active blog's canonical host over https, when it supports ssl" do
      conn = conn_with_blog(%Blog{host: "www.canonical-example.com", supports_ssl: true})

      assert BlogHelper.email_uri(conn) == %URI{
               scheme: "https",
               host: "www.canonical-example.com",
               port: 443
             }
    end

    test "uses the active blog's canonical host over http, when it does not support ssl" do
      conn = conn_with_blog(%Blog{host: "www.canonical-example.com", supports_ssl: false})

      assert BlogHelper.email_uri(conn) == %URI{
               scheme: "http",
               host: "www.canonical-example.com",
               port: 80
             }
    end

    test "treats a nil supports_ssl the same as false" do
      conn = conn_with_blog(%Blog{host: "www.canonical-example.com", supports_ssl: nil})

      assert BlogHelper.email_uri(conn) == %URI{
               scheme: "http",
               host: "www.canonical-example.com",
               port: 80
             }
    end

    test "falls back to the current request's own scheme/host/port when no blog is assigned" do
      conn = Plug.Test.conn(:get, "https://origin.www.jagaimo.com:8443/users/log-in")

      assert BlogHelper.email_uri(conn) == %URI{
               scheme: "https",
               host: "origin.www.jagaimo.com",
               port: 8443
             }
    end

    defp conn_with_blog(%Blog{} = blog) do
      :get
      |> Plug.Test.conn("https://test.www.jagaimo.com.lvh.me/users/log-in")
      |> Plug.Conn.assign(:blog, blog)
    end
  end
end
