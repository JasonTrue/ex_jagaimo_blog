defmodule ExJagaimoBlog.TimeZones do
  @moduledoc """
  Time zones for blogs and posts.

  Times are stored in UTC. A blog's zone is copied to each post when it's first
  published, so the post keeps its date and address if the blog's zone changes.
  """

  def names, do: Timex.timezones()

  # Only names, because Postgres and Timex disagree about offsets like "+09:00".
  def valid?(zone), do: zone in names()

  @doc "`datetime` as the clock showed it in `zone`, or unchanged without one."
  def shift(datetime, nil), do: datetime
  def shift(%DateTime{} = datetime, zone), do: Timex.Timezone.convert(datetime, zone)
end
