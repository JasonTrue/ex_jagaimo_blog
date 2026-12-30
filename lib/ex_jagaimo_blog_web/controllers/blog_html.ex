defmodule ExJagaimoBlogWeb.BlogHTML do
  use ExJagaimoBlogWeb, :html

  embed_templates "blog_html/*"

  attr :changeset, Ecto.Changeset, required: true
  attr :action, :string, required: true

  slot :appearance_tab,
    doc: "edit-only image upload widgets, omitted on the new-blog form"

  def blog_form(assigns)

  @tab_fields %{
    "Basic Settings" => ~w(name subheading description)a,
    "Analytics" => ~w(google_analytics)a,
    "Privacy & Legal" =>
      ~w(company_name company_address privacy_contact_email jurisdiction cookie_consent_enabled)a,
    "Image Upload" =>
      ~w(s3_bucket_name s3_region s3_auth_mode s3_access_key_id s3_secret_access_key)a,
    "Advanced Settings" => ~w(host image_cdn_url_pattern supports_ssl)a
  }

  @tab_order [
    "Basic Settings",
    "Analytics",
    "Privacy & Legal",
    "Image Upload",
    "Advanced Settings"
  ]

  @doc """
  Which settings tab to default to: the first one (in display order) with a
  validation error, so a rejected submission doesn't hide its own errors
  behind a tab the user never opens -- otherwise "Basic Settings".
  """
  def default_settings_tab(changeset) do
    error_fields = Keyword.keys(changeset.errors)

    Enum.find(@tab_order, "Basic Settings", fn tab ->
      Enum.any?(@tab_fields[tab], &(&1 in error_fields))
    end)
  end

  @doc "Whether any field shown on this settings tab has a validation error."
  def tab_has_error?(changeset, tab) do
    error_fields = Keyword.keys(changeset.errors)
    Enum.any?(@tab_fields[tab] || [], &(&1 in error_fields))
  end
end
