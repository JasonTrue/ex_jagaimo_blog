defmodule ExJagaimoBlog.Repo.Migrations.AddTimeZones do
  use Ecto.Migration

  def change do
    alter table(:blogs) do
      add :time_zone, :string, null: false, default: "Etc/UTC"
    end

    alter table(:posts) do
      add :time_zone, :string
    end
  end
end
