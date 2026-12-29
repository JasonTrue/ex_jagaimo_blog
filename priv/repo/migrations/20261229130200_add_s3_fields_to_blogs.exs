defmodule ExJagaimoBlog.Repo.Migrations.AddS3FieldsToBlogs do
  use Ecto.Migration

  def change do
    alter table(:blogs) do
      add :s3_bucket_name, :string
      add :s3_auth_mode, :string, default: "instance_profile", null: false
      add :s3_access_key_id, :string
      add :s3_secret_access_key, :binary
    end
  end
end
