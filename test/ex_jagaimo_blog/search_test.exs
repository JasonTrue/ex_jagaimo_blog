defmodule ExJagaimoBlog.SearchTest do
  # Not async: points the search client at a stand-in server.
  use ExJagaimoBlog.DataCase, async: false

  alias ExJagaimoBlog.Blogs
  alias ExJagaimoBlog.Search

  defmodule FakeMeilisearch do
    @moduledoc false
    import Plug.Conn

    def init(test_pid), do: test_pid

    def call(conn, test_pid) do
      {:ok, body, conn} = read_body(conn)
      send(test_pid, {:search_request, conn.method, conn.request_path, body})
      conn |> put_resp_content_type("application/json") |> send_resp(202, "{}")
    end
  end

  setup do
    {:ok, _} = Plug.Cowboy.http(FakeMeilisearch, self(), ref: __MODULE__, port: 0)
    original = Application.get_env(:ex_jagaimo_blog, Search)

    Application.put_env(:ex_jagaimo_blog, Search,
      enabled: true,
      url: "http://localhost:#{:ranch.get_port(__MODULE__)}"
    )

    on_exit(fn ->
      Application.put_env(:ex_jagaimo_blog, Search, original)
      Plug.Cowboy.shutdown(__MODULE__)
    end)
  end

  test "reindexing leaves drafts out, including unpublished posts" do
    insert(:post, title: "Out in the open")
    insert(:post, title: "Taken down", status: "draft")

    assert {:ok, [_chunk]} = Search.reindex_posts()
    assert_received {:search_request, "POST", _path, body}
    assert body =~ "Out in the open"
    refute body =~ "Taken down"
  end

  test "unpublishing a post removes it from search" do
    post = insert(:post)
    assert {:ok, _post} = Blogs.unpublish_post(post)
    path = "/indexes/posts/documents/#{post.id}"
    assert_receive {:search_request, "DELETE", ^path, _body}, 1000
  end
end
