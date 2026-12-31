defmodule ExJagaimoBlog.Repo.Migrations.AddDraftTokenToImages do
  use Ecto.Migration

  def change do
    alter table(:images) do
      add :draft_token, :string
    end

    create index(:images, [:draft_token])
  end
end
