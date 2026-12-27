defmodule ExJagaimoBlog.Repo.Migrations.CreateUsersAuthTables do
  use Ecto.Migration

  def change do
    # citext extension and a unique index on users.email already exist
    # (see legacy_schema.exs); this just adds the columns phx.gen.auth needs.
    alter table(:users) do
      add :hashed_password, :string
      add :confirmed_at, :naive_datetime
    end

    # The legacy app's users.encrypted_password column holds Devise's bcrypt
    # hashes, which aren't compatible with the Argon2 hashes this app now
    # uses for hashed_password, so it isn't backfilled. This login feature
    # hasn't been deployed yet, so no real user needs their old password
    # carried forward; everyone gets a fresh password via registration or
    # the password-reset flow instead.

    create table(:users_tokens) do
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :token, :binary, null: false
      add :context, :string, null: false
      add :sent_to, :string
      add :authenticated_at, :naive_datetime

      timestamps(updated_at: false)
    end

    create index(:users_tokens, [:user_id])
    create unique_index(:users_tokens, [:context, :token])
  end
end
