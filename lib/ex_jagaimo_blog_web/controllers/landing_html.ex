defmodule ExJagaimoBlogWeb.LandingHTML do
  use ExJagaimoBlogWeb, :html

  import ExJagaimoBlogWeb.PageLinks
  import ExJagaimoBlogWeb.ReadingTimeLabel
  import ExJagaimoBlogWeb.ShareDialog

  alias ExJagaimoBlog.SocialCards

  embed_templates "landing_html/*"
end
