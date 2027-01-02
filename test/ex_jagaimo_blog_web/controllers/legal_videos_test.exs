defmodule ExJagaimoBlogWeb.LegalVideosTest do
  use ExJagaimoBlogWeb.ConnCase, async: true

  test "the policies mention YouTube if the blog has videos from there", %{conn: conn} do
    blog = insert(:blog)
    conn = %{conn | host: blog.host}

    policies = fn ->
      for path <- [~p"/privacy-policy", ~p"/cookie-policy"],
          do: conn |> get(path) |> html_response(200)
    end

    for html <- policies.(), do: refute(html =~ "YouTube")

    insert(:post, blog: blog, has_youtube_video: true)

    for html <- policies.() do
      assert html =~ "YouTube"
      assert html =~ "https://policies.google.com/privacy"
    end

    assert hd(policies.()) =~ "your IP address"
  end
end
