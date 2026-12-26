defmodule ExJagaimoBlog.Repo.Migrations.CreateUsersAuthTables do
  use Ecto.Migration

  def change do
    # citext extension and a unique index on users.email already exist
    # (see legacy_schema.exs); this just adds the columns phx.gen.auth needs.
    alter table(:users) do
      add :hashed_password, :string
      add :confirmed_at, :naive_datetime
    end

    # The legacy app's users.encrypted_password column already holds real
    # bcrypt hashes (Devise's default). bcrypt_elixir verifies $2a$/$2b$/$2y$
    # hashes interchangeably, so existing passwords keep working without
    # requiring a reset.
    execute "UPDATE users SET hashed_password = encrypted_password WHERE encrypted_password ~ '^\\$2[aby]\\$'",
            ""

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
