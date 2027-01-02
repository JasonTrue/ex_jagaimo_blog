defmodule ExJagaimoBlogWeb.Helpers.BlogHelper do
  @moduledoc false

  alias ExJagaimoBlog.Blogs
  alias ExJagaimoBlog.Blogs.Blog
  use Gettext, backend: ExJagaimoBlogWeb.Gettext

  import Plug.Conn

  def maybe_set_blog(conn) do
    host = conn.host

    case Blogs.get_blog_by_host(host, domain_opts()) do
      %Blog{} = blog -> conn |> assign(:blog, blog)
      nil -> conn
    end
  end

  def domain_opts() do
    ExJagaimoBlogWeb.Endpoint.config(:domain_opts, [])
  end

  @doc """
  Whether a WebSocket's Origin header names a host this app actually serves a
  blog for -- used as the LiveView socket's `check_origin` MFA, since the
  endpoint's own static `url: [host: ...]` config (Phoenix's usual
  check_origin target) isn't meaningful here: this app answers for whichever
  of several blog hosts a request names, not one fixed host.
  """
  def valid_origin?(%URI{host: host}) when is_binary(host) do
    not is_nil(Blogs.get_blog_by_host(host, domain_opts()))
  end

  def valid_origin?(_uri), do: false

  @doc """
  The %URI{} that transactional emails (login/confirmation/password reset/
  update-email/etc.) should build their links against: the active blog's
  canonical host (`conn.assigns[:blog].host`) when one was resolved for this
  request, falling back to the current request's own host otherwise (e.g. a
  path with no blog match).

  This matters because the request's own host can be an alias or test domain
  that still resolves to a blog via `domain_opts`' `optional_suffixes` (see
  `ExJagaimoBlog.Blogs.query_blogs_by_host/2`) -- the canonical host is the
  one actually meant to be public-facing.

  The scheme is always https, unless the request's own host is a localtest
  deployment (`domain_opts`' `host_suffix`, e.g. local dev/test running over
  plain http) -- in which case the request's own scheme/port are kept, since
  there's no TLS available to use there. `blog.supports_ssl` is unrelated to
  this -- it only marks whether a certificate has been provisioned for the
  blog's canonical domain.
  """
  def email_uri(%Plug.Conn{} = conn) do
    host = blog_host(conn) || conn.host

    if localtest_deployment?(conn.host) do
      %URI{scheme: Atom.to_string(conn.scheme), host: host, port: conn.port}
    else
      %URI{scheme: "https", host: host, port: 443}
    end
  end

  @doc "The active blog's own host, if this request has a blog."
  def blog_host(%Plug.Conn{assigns: %{blog: %Blog{host: host}}}) when is_binary(host), do: host
  def blog_host(%Plug.Conn{}), do: nil

  @doc "Whether `host` is a local dev/test address, served over plain http."
  def localtest_deployment?(host) do
    case host_suffix() do
      "" -> false
      suffix -> String.ends_with?(host, suffix)
    end
  end

  defp host_suffix do
    domain_opts() |> Enum.into(%{}) |> Map.get(:host_suffix, "")
  end

  def convert_date_params_to_fields(params) do
    params
    |> Map.take(["year", "month", "day"])
    |> Map.new(fn {k, v} -> {String.to_atom(k), parse_integer_or_nil(v)} end)
    |> Enum.reject(fn {_, v} -> is_nil(v) end)
    |> Map.new()
  end

  def has_date_filter?(params) do
    params
    |> Map.take(["year", "month", "day"])
    |> Enum.any?()
  end

  def posts_list_title(blog, params \\ []) do
    opts =
      params
      |> Enum.into(%{date: nil, tags: nil})
      |> Map.update!(:tags, &if(&1 == [], do: nil, else: &1))

    build_posts_list_title(blog, opts)
  end

  defp build_posts_list_title(nil, %{date: nil, tags: nil}), do: gettext("Posts")

  defp build_posts_list_title(nil, %{date: %{year: nil, month: nil, day: nil}, tags: nil}),
    do: gettext("Posts")

  defp build_posts_list_title(nil, %{date: %{} = date, tags: nil}) when map_size(date) == 0,
    do: gettext("Posts")

  defp build_posts_list_title(nil, %{date: %{} = date, tags: nil}) do
    gettext("%{date} posts", date: construct_date_from_params(date))
  end

  defp build_posts_list_title(nil, %{date: %{} = date, tags: [_ | _] = tags}) do
    joined_tags = tags |> Stream.map(fn tag -> "\"#{tag}\"" end) |> Enum.join(", ")

    gettext("%{date} posts tagged %{tags}",
      date: construct_date_from_params(date),
      tags: joined_tags
    )
  end

  defp build_posts_list_title(%Blog{name: blog_name}, %{date: nil, tags: nil}),
    do: gettext("Posts: %{blog_name}", blog_name: blog_name)

  defp build_posts_list_title(%Blog{} = blog, %{
         date: %{year: nil, month: nil, day: nil},
         tags: nil
       }),
       do: build_posts_list_title(blog, %{date: nil, tags: nil})

  defp build_posts_list_title(%Blog{name: blog_name}, %{date: %{} = date, tags: nil})
       when map_size(date) == 0,
       do: gettext("Posts: %{blog_name}", blog_name: blog_name)

  defp build_posts_list_title(%Blog{name: blog_name}, %{date: %{} = date, tags: nil}) do
    gettext("%{date} posts: %{blog_name}",
      date: construct_date_from_params(date),
      blog_name: blog_name
    )
  end

  defp build_posts_list_title(%Blog{name: blog_name}, %{date: date, tags: [_ | _] = tags})
       when map_size(date) == 0 do
    gettext("Posts tagged %{tags}: %{blog_name}", tags: join_tags(tags), blog_name: blog_name)
  end

  defp build_posts_list_title(%Blog{} = blog, %{
         date: %{year: nil, month: nil, day: nil},
         tags: [_ | _] = tags
       }),
       do: build_posts_list_title(blog, %{date: %{}, tags: tags})

  defp build_posts_list_title(%Blog{name: blog_name}, %{date: %{} = date, tags: [_ | _] = tags}) do
    gettext("%{date} posts tagged %{tags}: %{blog_name}",
      date: construct_date_from_params(date),
      blog_name: blog_name,
      tags: join_tags(tags)
    )
  end

  defp join_tags([_ | _] = tags) do
    tags |> Stream.map(fn tag -> "\"#{tag}\"" end) |> Enum.join(", ")
  end

  # A little sloppy, as it only returns the parameters; should translate month into month name
  # at least. (adds to TODO-list)
  def construct_date_from_params(%{year: year, month: month, day: day}),
    do:
      dgettext("datetime", "%{month} %{day}, %{year}",
        year: year,
        month: to_month_name(month),
        day: day
      )

  def construct_date_from_params(%{year: year, month: month}),
    do: dgettext("datetime", "%{month} %{year}", year: year, month: to_month_name(month))

  def construct_date_from_params(%{year: year}), do: year

  def construct_date_from_params(%{} = ymd) do
    not_specified = gettext("Not specified")

    gettext("Year: %{year}, Month: %{month}, Day: %{day}",
      year: not_specified,
      month: to_month_name(Map.get(ymd, :month)) || not_specified,
      day: Map.get(ymd, :day) || not_specified
    )
  end

  defp to_month_name(month_number) do
    case Timex.month_name(month_number) do
      {:error, _} -> nil
      value -> value
    end
  end

  defp parse_integer_or_nil(text) when is_binary(text) do
    case Integer.parse(text) do
      {integer, ""} -> integer
      _other -> nil
    end
  end

  defp parse_integer_or_nil(_), do: nil

  def parse_page_number(text) do
    page_number = parse_integer_or_nil(text)

    cond do
      page_number == nil -> 1
      page_number < 1 -> 1
      true -> page_number
    end
  end
end
