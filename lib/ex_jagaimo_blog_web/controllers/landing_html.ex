defmodule ExJagaimoBlogWeb.LandingHTML do
  use ExJagaimoBlogWeb, :html

  import ExJagaimoBlogWeb.PageLinks
  import ExJagaimoBlogWeb.ReadingTimeLabel
  import ExJagaimoBlogWeb.ShareDialog

  embed_templates "landing_html/*"
end
