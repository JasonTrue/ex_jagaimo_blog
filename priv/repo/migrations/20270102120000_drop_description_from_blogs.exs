defmodule ExJagaimoBlog.Repo.Migrations.DropDescriptionFromBlogs do
  use Ecto.Migration

  # Each blog's text moved to its About page in 20270102100000. Rolling back
  # brings back the column, but not the text.
  def change do
    alter table(:blogs) do
      remove :description, :text
    end
  end
end
