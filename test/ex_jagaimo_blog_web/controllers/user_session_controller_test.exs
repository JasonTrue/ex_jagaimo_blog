defmodule ExJagaimoBlogWeb.UserSessionControllerTest do
  use ExJagaimoBlogWeb.ConnCase, async: true

  import Swoosh.TestAssertions

  alias ExJagaimoBlog.AccountsFixtures

  describe "POST /users/log-in (magic link request)" do
    test "the delivered email links to the active blog's canonical host, not an alias host that resolved to it",
         %{conn: conn} do
      user = AccountsFixtures.unconfirmed_user_fixture()
      blog = insert(:blog, host: "canonical.example.com")

      conn =
        conn
        |> Map.put(:host, "canonical.example.com.localtest.me")
        |> post(~p"/users/log-in", %{"user" => %{"email" => user.email}})

      assert redirected_to(conn) == ~p"/users/log-in"

      # the request itself is on a .localtest.me host, so the scheme stays
      # http (ConnTest's default) -- only the host swaps to the canonical one
      assert_email_sent(fn email ->
        assert email.text_body =~ "http://#{blog.host}/users/log-in/"
        refute email.text_body =~ "canonical.example.com.localtest.me"
        true
      end)
    end

    test "forces https when falling back to the current request's host, for a non-localtest host",
         %{conn: conn} do
      user = AccountsFixtures.unconfirmed_user_fixture()

      conn =
        conn
        |> Map.put(:host, "no-blog-matches-this.example.com")
        |> post(~p"/users/log-in", %{"user" => %{"email" => user.email}})

      assert redirected_to(conn) == ~p"/users/log-in"

      assert_email_sent(fn email ->
        assert email.text_body =~ "https://no-blog-matches-this.example.com/users/log-in/"
      end)
    end

    test "keeps the current request's own scheme when falling back on a localtest host",
         %{conn: conn} do
      user = AccountsFixtures.unconfirmed_user_fixture()

      conn =
        conn
        |> Map.put(:host, "no-blog-matches-this.localtest.me")
        |> post(~p"/users/log-in", %{"user" => %{"email" => user.email}})

      assert redirected_to(conn) == ~p"/users/log-in"

      assert_email_sent(fn email ->
        assert email.text_body =~ "http://no-blog-matches-this.localtest.me/users/log-in/"
      end)
    end
  end
end
