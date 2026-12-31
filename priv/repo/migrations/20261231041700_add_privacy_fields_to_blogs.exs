defmodule ExJagaimoBlog.Repo.Migrations.AddPrivacyFieldsToBlogs do
  use Ecto.Migration

  def change do
    alter table(:blogs) do
      add :company_name, :string
      add :company_address, :string
      add :privacy_contact_email, :string
      add :jurisdiction, :string
    end
  end
end
