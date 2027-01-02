defmodule ExJagaimoBlog.Settings.SiteSettings do
  use Ecto.Schema
  import Ecto.Changeset

  alias ExJagaimoBlog.Summaries

  @timestamps_opts [type: :utc_datetime]

  @providers ~w(none s3)
  @summary_providers ~w(none anthropic aws)

  schema "site_settings" do
    field :image_upload_provider, :string
    field :summary_provider, :string, default: "none"

    timestamps()
  end

  def providers, do: @providers
  def summary_providers, do: @summary_providers

  def changeset(site_settings, attrs) do
    site_settings
    |> cast(attrs, [:image_upload_provider, :summary_provider])
    |> validate_required([:image_upload_provider, :summary_provider])
    |> validate_inclusion(:image_upload_provider, @providers)
    |> validate_change(:summary_provider, &validate_summary_provider/2)
  end

  defp validate_summary_provider(field, provider) do
    cond do
      provider not in @summary_providers ->
        [{field, "is invalid"}]

      not Summaries.configured?(provider) ->
        [{field, "has no credentials configured on this server"}]

      true ->
        []
    end
  end
end
