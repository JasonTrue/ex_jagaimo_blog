defmodule ExJagaimoBlog.AuthorLinksTest do
  use ExJagaimoBlog.DataCase, async: true

  alias ExJagaimoBlog.Accounts
  alias ExJagaimoBlog.Accounts.Link

  defp save(rows), do: Accounts.update_user_links(insert(:user), %{"links" => rows})

  test "links are kept in the order given, and can be replaced or cleared" do
    {:ok, user} =
      save([%{"url" => "https://b.example/me"}, %{"label" => "A", "url" => "http://a.example"}])

    assert [%{url: "https://b.example/me"}, %{label: "A", url: "http://a.example"}] =
             Accounts.get_user!(user.id).links

    {:ok, user} = Accounts.update_user_links(user, %{"links" => []})
    assert Accounts.get_user!(user.id).links == []
  end

  test "an address without https:// gets it" do
    assert {:ok, %{links: [%{url: "https://github.com/me"}]}} =
             save([%{"url" => " github.com/me "}])
  end

  test "anything that isn't a web address is refused" do
    for url <-
          ~w[javascript:alert(1) JavaScript://x.com/%0aalert(1) data:text/html,x mailto:me@example.com
             ftp://example.com @me@mastodon.social https:// localhost https://user:pw@example.com] ++
            ["", "https://exa mple.com"] do
      assert {:error, changeset} = save([%{"url" => url}])
      assert %{links: [%{url: [_ | _]}]} = errors_on(changeset)
    end
  end

  test "there's a limit to how many links an author can have" do
    row = %{"url" => "https://example.com"}
    assert {:ok, _} = save(List.duplicate(row, 20))
    assert {:error, _} = save(List.duplicate(row, 21))
  end

  test "well-known services are recognized, including lookalike addresses that aren't them" do
    for {url, service} <- [
          {"https://github.com/me", :github},
          {"https://www.linkedin.com/in/me", :linkedin},
          {"https://twitter.com/me", :x},
          {"https://x.com/me", :x},
          {"https://bsky.app/profile/me", :bluesky},
          {"https://mastodon.social/@me", :mastodon},
          {"https://mastodon.example/@me", :mastodon},
          {"https://notgithub.com/me", nil},
          {"https://github.com.example.org", nil}
        ] do
      assert Link.service(%Link{url: url}) == service
    end
  end

  test "a link without a label is named after its service or site" do
    assert Link.name(%Link{label: "My code", url: "https://github.com/me"}) == "My code"
    assert Link.name(%Link{url: "https://github.com/me"}) == "GitHub"
    assert Link.name(%Link{url: "https://www.example.com/me"}) == "example.com"
  end
end
