defmodule ExJagaimoBlog.AccountsTest do
  use ExJagaimoBlog.DataCase

  alias ExJagaimoBlog.Accounts
  alias ExJagaimoBlog.Accounts.User

  import ExJagaimoBlog.AccountsFixtures

  describe "get_user_by_email_and_password/2 with a legacy bcrypt password" do
    test "succeeds and upgrades the stored hash to argon2" do
      user = unconfirmed_user_fixture()
      password = valid_user_password()
      legacy_user = set_legacy_bcrypt_password(user, password)

      assert User.legacy_password_hash?(legacy_user)

      assert %User{} = found = Accounts.get_user_by_email_and_password(user.email, password)
      refute User.legacy_password_hash?(found)

      # the upgrade was persisted, not just reflected on the in-memory struct
      reloaded = Accounts.get_user!(user.id)
      refute User.legacy_password_hash?(reloaded)
      assert Accounts.get_user_by_email_and_password(user.email, password)
    end

    test "fails with the wrong password and leaves the legacy hash in place" do
      user = unconfirmed_user_fixture()
      set_legacy_bcrypt_password(user, valid_user_password())

      refute Accounts.get_user_by_email_and_password(user.email, "wrong password")

      assert User.legacy_password_hash?(Accounts.get_user!(user.id))
    end
  end

  describe "change_user_bio/2 and update_user_bio/2" do
    test "change_user_bio/2 returns a changeset with the given bio" do
      user = unconfirmed_user_fixture()

      changeset = Accounts.change_user_bio(user, %{"bio" => "<p>Hi there</p>"})

      assert changeset.valid?
      assert Ecto.Changeset.get_change(changeset, :bio) == "<p>Hi there</p>"
    end

    test "update_user_bio/2 persists the bio" do
      user = unconfirmed_user_fixture()

      assert {:ok, updated} = Accounts.update_user_bio(user, %{"bio" => "<p>About me</p>"})
      assert updated.bio == "<p>About me</p>"
      assert Accounts.get_user!(user.id).bio == "<p>About me</p>"
    end

    test "update_user_bio/2 can clear the bio back to blank" do
      user = unconfirmed_user_fixture()
      {:ok, user} = Accounts.update_user_bio(user, %{"bio" => "<p>About me</p>"})

      assert {:ok, updated} = Accounts.update_user_bio(user, %{"bio" => ""})
      assert updated.bio == nil
    end
  end

  #  alias ExJagaimoBlog.Accounts
  #
  #  describe "users" do
  #    alias ExJagaimoBlog.Accounts.User
  #
  #    @valid_attrs %{}
  #    @update_attrs %{}
  #    @invalid_attrs %{}
  #
  #    def user_fixture(attrs \\ %{}) do
  #      {:ok, user} =
  #        attrs
  #        |> Enum.into(@valid_attrs)
  #        |> Accounts.create_user()
  #
  #      user
  #    end
  #
  #    test "list_users/0 returns all users" do
  #      user = user_fixture()
  #      assert Accounts.list_users() == [user]
  #    end
  #
  #    test "get_user!/1 returns the user with given id" do
  #      user = user_fixture()
  #      assert Accounts.get_user!(user.id) == user
  #    end
  #
  #    test "create_user/1 with valid data creates a user" do
  #      assert {:ok, %User{} = user} = Accounts.create_user(@valid_attrs)
  #    end
  #
  #    test "create_user/1 with invalid data returns error changeset" do
  #      assert {:error, %Ecto.Changeset{}} = Accounts.create_user(@invalid_attrs)
  #    end
  #
  #    test "update_user/2 with valid data updates the user" do
  #      user = user_fixture()
  #      assert {:ok, %User{} = user} = Accounts.update_user(user, @update_attrs)
  #    end
  #
  #    test "update_user/2 with invalid data returns error changeset" do
  #      user = user_fixture()
  #      assert {:error, %Ecto.Changeset{}} = Accounts.update_user(user, @invalid_attrs)
  #      assert user == Accounts.get_user!(user.id)
  #    end
  #
  #    test "delete_user/1 deletes the user" do
  #      user = user_fixture()
  #      assert {:ok, %User{}} = Accounts.delete_user(user)
  #      assert_raise Ecto.NoResultsError, fn -> Accounts.get_user!(user.id) end
  #    end
  #
  #    test "change_user/1 returns a user changeset" do
  #      user = user_fixture()
  #      assert %Ecto.Changeset{} = Accounts.change_user(user)
  #    end
  #  end
end
