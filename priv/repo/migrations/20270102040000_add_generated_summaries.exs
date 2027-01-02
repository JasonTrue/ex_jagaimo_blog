defmodule ExJagaimoBlog.Repo.Migrations.AddGeneratedSummaries do
  use Ecto.Migration

  def change do
    alter table(:site_settings) do
      add :summary_provider, :string, default: "none", null: false
    end

    alter table(:posts) do
      add :generated_summary, :text
      add :generated_summary_digest, :text
    end
  end
end
