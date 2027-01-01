defmodule ExJagaimoBlog.Repo.Migrations.AddSocialCardFieldsToPosts do
  use Ecto.Migration

  def change do
    alter table(:posts) do
      add :summary, :text
      add :social_image_url, :text
    end
  end
end
