defmodule ExJagaimoBlog.Settings.SiteSettings do
  use Ecto.Schema
  import Ecto.Changeset

  @timestamps_opts [type: :utc_datetime]

  @providers ~w(none s3)

  schema "site_settings" do
    field :image_upload_provider, :string

    timestamps()
  end

  def providers, do: @providers

  def changeset(site_settings, attrs) do
    site_settings
    |> cast(attrs, [:image_upload_provider])
    |> validate_required([:image_upload_provider])
    |> validate_inclusion(:image_upload_provider, @providers)
  end
end
