defmodule ExJagaimoBlog.Repo.Migrations.AddLinksToUsers do
  use Ecto.Migration

  def change do
    alter table(:users) do
      add :links, :jsonb, default: "[]", null: false
    end
  end
end
