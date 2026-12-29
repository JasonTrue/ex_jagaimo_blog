defmodule ExJagaimoBlogWeb.UserRegistrationController do
  use ExJagaimoBlogWeb, :controller

  alias ExJagaimoBlog.Accounts
  alias ExJagaimoBlog.Accounts.User

  import ExJagaimoBlogWeb.Helpers.BlogHelper, only: [email_uri: 1, maybe_set_blog: 1]

  plug :put_blog_assign

  defp put_blog_assign(conn, _opts), do: maybe_set_blog(conn)

  def new(conn, _params) do
    changeset = Accounts.change_user_email(%User{})
    render(conn, "new.html", changeset: changeset, title: gettext("Register"))
  end

  def create(conn, %{"user" => user_params}) do
    case Accounts.register_user(user_params) do
      {:ok, user} ->
        {:ok, _} =
          Accounts.deliver_login_instructions(
            user,
            &url(email_uri(conn), ~p"/users/log-in/#{&1}")
          )

        conn
        |> put_flash(
          :info,
          "An email was sent to #{user.email}, please access it to confirm your account."
        )
        |> redirect(to: ~p"/users/log-in")

      {:error, %Ecto.Changeset{} = changeset} ->
        render(conn, "new.html", changeset: changeset, title: gettext("Register"))
    end
  end
end
