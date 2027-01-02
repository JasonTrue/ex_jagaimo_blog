defmodule ExJagaimoBlogWeb.ReadingTimeLabel do
  @moduledoc """
  How long a post takes to read, for beside its date.
  """
  use Phoenix.Component
  use Gettext, backend: ExJagaimoBlogWeb.Gettext

  attr :story, :string, required: true

  def reading_time(assigns) do
    assigns = assign(assigns, :minutes, ExJagaimoBlog.ReadingTime.minutes(assigns.story))

    ~H"""
    <span :if={@minutes}>
      &middot; {ngettext("%{count} min read", "%{count} min read", @minutes)}
    </span>
    """
  end
end
