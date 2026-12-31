defmodule ExJagaimoBlogWeb.LegalHTML do
  use ExJagaimoBlogWeb, :html

  alias ExJagaimoBlog.Blogs.Blog

  embed_templates "legal_html/*"

  @doc "The name to identify the data controller by: company_name, falling back to the blog's own name when blank."
  def controller_name(%Blog{company_name: name}) when name not in [nil, ""], do: name
  def controller_name(%Blog{name: name}), do: name

  @doc false
  def present?(value), do: value not in [nil, ""]

  @doc "Today's date, formatted for the \"auto-generated on\" notice."
  def generated_on, do: Calendar.strftime(Date.utc_today(), "%B %-d, %Y")

  @doc "Describes the visitor's current cookie-consent decision, if any."
  def consent_status_text("accepted"),
    do: dgettext("legal", "You have accepted non-essential cookies.")

  def consent_status_text("rejected"),
    do: dgettext("legal", "You have rejected non-essential cookies.")

  def consent_status_text(_),
    do: dgettext("legal", "You haven't made a choice about non-essential cookies yet.")
end
