defmodule ExJagaimoBlogWeb.SiteSettingsHTML do
  use ExJagaimoBlogWeb, :html

  def summary_provider_options do
    Enum.map(ExJagaimoBlog.Settings.SiteSettings.summary_providers(), &{provider_label(&1), &1})
  end

  defp provider_label("none"), do: gettext("Off")
  defp provider_label("anthropic"), do: gettext("Claude, directly from Anthropic")
  defp provider_label("aws"), do: gettext("Claude, through AWS")

  embed_templates "site_settings_html/*"
end
