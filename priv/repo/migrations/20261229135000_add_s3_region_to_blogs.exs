defmodule ExJagaimoBlog.Repo.Migrations.AddS3RegionToBlogs do
  use Ecto.Migration

  def change do
    alter table(:blogs) do
      add :s3_region, :string
    end
  end
end
