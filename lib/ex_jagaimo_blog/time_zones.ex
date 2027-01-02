defmodule ExJagaimoBlog.TimeZones do
  @moduledoc """
  Time zones for blogs and posts.

  Times are stored in UTC. A blog's zone is copied to each post when it's first
  published, so the post keeps its date and address if the blog's zone changes.
  """

  def names, do: Timex.timezones()

  # Only names, because Postgres and Timex disagree about offsets like "+09:00".
  def valid?(zone), do: zone in names()

  @doc """
  The moment a clock in `zone` shows `local`, such as "2027-01-05T09:00". A time
  skipped by daylight saving becomes the one just after the gap, and the first
  one is used if it comes twice.
  """
  def from_local(local, zone) when is_binary(local) do
    with {:ok, naive} <- parse(local) do
      case DateTime.from_naive(naive, zone, Tzdata.TimeZoneDatabase) do
        {:ok, datetime} ->
          {:ok, DateTime.shift_zone!(datetime, "Etc/UTC")}

        {:ambiguous, first, _second} ->
          {:ok, DateTime.shift_zone!(first, "Etc/UTC")}

        {:gap, _before, after_gap} ->
          {:ok, after_gap |> DateTime.shift_zone!("Etc/UTC") |> DateTime.truncate(:second)}

        {:error, _reason} ->
          :error
      end
    end
  end

  def from_local(_local, _zone), do: :error

  # Browsers leave out the seconds.
  defp parse(local) do
    with {:error, _} <- NaiveDateTime.from_iso8601(local),
         {:error, _} <- NaiveDateTime.from_iso8601(local <> ":00"),
         do: :error
  end

  @doc "`datetime` as the clock showed it in `zone`, or unchanged without one."
  def shift(datetime, nil), do: datetime
  def shift(%DateTime{} = datetime, zone), do: Timex.Timezone.convert(datetime, zone)
end
