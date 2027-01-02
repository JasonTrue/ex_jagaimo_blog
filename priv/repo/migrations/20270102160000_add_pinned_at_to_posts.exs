defmodule ExJagaimoBlog.Repo.Migrations.AddPinnedAtToPosts do
  use Ecto.Migration

  def change do
    alter table(:posts) do
      add :pinned_at, :utc_datetime_usec
    end
  end
end
