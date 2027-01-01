defmodule ExJagaimoBlog.Repo.Migrations.AddVariantsToImages do
  use Ecto.Migration

  def change do
    alter table(:images) do
      add :variants, :map, null: false, default: %{}
    end
  end
end
