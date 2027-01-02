defmodule ExJagaimoBlog.Repo.Migrations.AddShareTokenToPosts do
  use Ecto.Migration

  def change do
    alter table(:posts) do
      add :share_token, :text
    end

    create unique_index(:posts, [:share_token])
  end
end
