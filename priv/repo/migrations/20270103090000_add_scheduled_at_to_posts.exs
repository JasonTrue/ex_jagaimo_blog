defmodule ExJagaimoBlog.Repo.Migrations.AddScheduledAtToPosts do
  use Ecto.Migration

  def change do
    alter table(:posts) do
      add :scheduled_at, :utc_datetime
    end
  end
end
