defmodule ExJagaimoBlogWeb.PostHTML do
  use ExJagaimoBlogWeb, :html

  import ExJagaimoBlogWeb.CommentList
  import ExJagaimoBlogWeb.PageLinks
  import ExJagaimoBlogWeb.ReadingTimeLabel
  import ExJagaimoBlogWeb.RelatedPostsList
  import ExJagaimoBlogWeb.ShareDialog

  alias ExJagaimoBlog.TimeZones

  embed_templates "post_html/*"

  attr :revision, :map, required: true
  attr :blog, :map, required: true

  @doc "When a version was written, by whom, and whether it was saved or autosaved."
  def revision_details(assigns) do
    ~H"""
    {saved_time(@revision.updated_at, @blog)}
    <span :if={@revision.user}>&middot; {@revision.user.name}</span>
    <span :if={!@revision.saved}>&middot; {gettext("Autosaved")}</span>
    """
  end

  attr :changeset, :map, required: true
  attr :post, :map, required: true
  attr :blog, :map, required: true

  @doc "Whether saving a draft publishes it now or at a chosen time."
  def publish_options(assigns) do
    params = assigns.changeset.params || %{}

    saved =
      if at = assigns.post.scheduled_at,
        do: at |> TimeZones.shift(assigns.blog.time_zone) |> Calendar.strftime("%Y-%m-%dT%H:%M")

    assigns =
      assign(assigns,
        later: Map.get(params, "when", if(saved, do: "later")) == "later",
        value: Map.get(params, "scheduled_at", saved),
        error: Keyword.has_key?(assigns.changeset.errors, :scheduled_at)
      )

    ~H"""
    <fieldset id="publish-options" class="group">
      <legend class="label mb-1">{gettext("When you save")}</legend>
      <div class="flex flex-wrap items-center gap-x-6 gap-y-1">
        <label class="flex items-center gap-2 pointer-coarse:min-h-11">
          <input type="radio" name="post[when]" value="now" checked={!@later} class="radio radio-sm" />
          {gettext("Publish now")}
        </label>
        <label class="flex items-center gap-2 pointer-coarse:min-h-11">
          <input type="radio" name="post[when]" value="later" checked={@later} class="radio radio-sm" />
          {gettext("Schedule for later")}
        </label>
      </div>
      <div class="hidden group-has-[[value=later]:checked]:block pt-2">
        <label for="post_scheduled_at" class="text-sm">
          {gettext("Date and time (%{zone})", zone: @blog.time_zone)}
        </label>
        <input
          type="datetime-local"
          id="post_scheduled_at"
          name="post[scheduled_at]"
          value={@value}
          class={["input block mt-1 pointer-coarse:h-11", @error && "input-error"]}
          aria-describedby={@error && "scheduled-at-error"}
        />
        <p :if={@error} id="scheduled-at-error" class="text-sm text-error pt-1">
          {gettext("Choose a date and time in the future.")}
        </p>
      </div>
    </fieldset>
    """
  end

  @doc """
  Builds the /archive path for the given selected tags, so the date filter
  form (and its "Clear" link) can preserve whatever tag filter is currently
  active instead of dropping it.
  """
  def archive_tags_path([]), do: ~p"/archive"
  def archive_tags_path(tags), do: ~p"/archive/tags/#{tags}"

  @doc """
  The "self" link for an archive atom feed: the current request path,
  unchanged if it already ends in ".atom" (already unambiguous), or
  else with `_format=atom` forced into the query string regardless of
  whether the request actually arrived via that param or an Accept
  header, so the link still resolves to atom if fetched plainly later.
  """
  def archive_atom_self_url(conn), do: absolute_url(conn, archive_atom_path(conn))

  def archive_atom_id(conn), do: feed_id(conn, archive_atom_path(conn))

  defp archive_atom_path(conn) do
    if String.ends_with?(conn.request_path, ".atom") do
      conn.request_path <> query_suffix(conn, drop: ["_format"])
    else
      query = conn.query_params |> Map.put("_format", "atom") |> URI.encode_query()
      conn.request_path <> "?" <> query
    end
  end

  @doc """
  The "alternate" (html) link for an archive atom feed: the same request
  path and filters, with a ".atom" path suffix or an atom-only
  `_format` query param (whichever got us here) dropped.
  """
  def archive_html_alternate_url(conn) do
    path = String.replace_suffix(conn.request_path, ".atom", "")

    absolute_url(conn, path <> query_suffix(conn, drop: ["_format"]))
  end

  defp query_suffix(conn, drop: keys) do
    case conn.query_params |> Map.drop(keys) |> URI.encode_query() do
      "" -> ""
      query -> "?" <> query
    end
  end
end
