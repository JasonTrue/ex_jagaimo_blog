defmodule ExJagaimoBlogWeb.LegalVideosTest do
  use ExJagaimoBlogWeb.ConnCase, async: true

  @video ~s(<div data-youtube-video=""><iframe src="https://www.youtube-nocookie.com/embed/4-NKEJfnKTU"></iframe></div>)

  setup %{conn: conn} do
    blog = insert(:blog)
    %{conn: %{conn | host: blog.host}, blog: blog}
  end

  defp mentions_videos?(conn) do
    [privacy, cookies] =
      for path <- [~p"/privacy-policy", ~p"/cookie-policy"],
          do: conn |> get(path) |> html_response(200) =~ "YouTube"

    assert privacy == cookies
    privacy
  end

  test "the policies mention YouTube once a published post has a video", ctx do
    insert(:post, blog: ctx.blog, story: "<p>I like YouTube.</p>")
    insert(:post, blog: ctx.blog, story: @video, status: "draft")
    insert(:post, story: @video)
    refute mentions_videos?(ctx.conn)

    insert(:post, blog: ctx.blog, story: @video)
    assert mentions_videos?(ctx.conn)

    html = ctx.conn |> get(~p"/privacy-policy") |> html_response(200)
    assert html =~ "your IP address"
    assert html =~ "https://policies.google.com/privacy"
  end

  test "or a published page has one", ctx do
    page = insert(:page, blog: ctx.blog, body: @video, published: false)
    refute mentions_videos?(ctx.conn)

    page |> Ecto.Changeset.change(published: true) |> ExJagaimoBlog.Repo.update!()
    assert mentions_videos?(ctx.conn)
  end
end
