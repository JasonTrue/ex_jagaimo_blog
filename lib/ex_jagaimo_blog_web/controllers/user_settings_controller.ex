defmodule ExJagaimoBlogWeb.UserSettingsController do
  use ExJagaimoBlogWeb, :controller

  alias ExJagaimoBlog.Accounts
  alias ExJagaimoBlog.Blogs
  alias ExJagaimoBlogWeb.UserAuth

  import ExJagaimoBlogWeb.UserAuth, only: [require_sudo_mode: 2]
  import ExJagaimoBlogWeb.Helpers.BlogHelper, only: [email_uri: 1, maybe_set_blog: 1]

  plug :assign_title
  plug :require_sudo_mode
  plug :assign_email_and_password_changesets
  plug :put_blog_assign
  plug :assign_authored_blogs

  defp assign_title(conn, _opts), do: assign(conn, :title, gettext("Account settings"))

  defp put_blog_assign(conn, _opts), do: maybe_set_blog(conn)

  defp assign_authored_blogs(conn, _opts) do
    assign(conn, :authored_blogs, Blogs.list_authored_blogs(conn.assigns.current_scope.user))
  end

  def edit(conn, _params) do
    render(conn, "edit.html")
  end

  def update(conn, %{"action" => "update_email"} = params) do
    %{"user" => user_params} = params
    user = conn.assigns.current_scope.user

    case Accounts.change_user_email(user, user_params) do
      %{valid?: true} = changeset ->
        Accounts.deliver_user_update_email_instructions(
          Ecto.Changeset.apply_action!(changeset, :insert),
          user.email,
          &url(email_uri(conn), ~p"/users/settings/confirm-email/#{&1}")
        )

        conn
        |> put_flash(
          :info,
          "A link to confirm your email change has been sent to the new address."
        )
        |> redirect(to: ~p"/users/settings")

      changeset ->
        render(conn, "edit.html", email_changeset: %{changeset | action: :insert})
    end
  end

  def update(conn, %{"action" => "update_password"} = params) do
    %{"user" => user_params} = params
    user = conn.assigns.current_scope.user

    case Accounts.update_user_password(user, user_params) do
      {:ok, {user, _}} ->
        conn
        |> put_flash(:info, "Password updated successfully.")
        |> put_session(:user_return_to, ~p"/users/settings")
        |> UserAuth.log_in_user(user)

      {:error, changeset} ->
        render(conn, "edit.html", password_changeset: changeset)
    end
  end

  def update(conn, %{"action" => "update_bio"} = params) do
    %{"user" => user_params} = params
    user = conn.assigns.current_scope.user

    case Accounts.update_user_bio(user, user_params) do
      {:ok, _user} ->
        conn
        |> put_flash(:info, "Biography updated successfully.")
        |> redirect(to: ~p"/users/settings")

      {:error, changeset} ->
        render(conn, "edit.html", bio_changeset: changeset)
    end
  end

  def confirm_email(conn, %{"token" => token}) do
    case Accounts.update_user_email(conn.assigns.current_scope.user, token) do
      {:ok, _user} ->
        conn
        |> put_flash(:info, "Email changed successfully.")
        |> redirect(to: ~p"/users/settings")

      {:error, _} ->
        conn
        |> put_flash(:error, "Email change link is invalid or it has expired.")
        |> redirect(to: ~p"/users/settings")
    end
  end

  defp assign_email_and_password_changesets(conn, _opts) do
    user = conn.assigns.current_scope.user

    conn
    |> assign(:email_changeset, Accounts.change_user_email(user))
    |> assign(:password_changeset, Accounts.change_user_password(user))
    |> assign(:bio_changeset, Accounts.change_user_bio(user))
  end
end
