defmodule ExJagaimoBlog.Accounts.Link do
  @moduledoc """
  One of an author's links to a social media profile or website, shown on
  their author page and posts. Stored with the user, in display order.
  """
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key false
  embedded_schema do
    field :label, :string
    field :url, :string
  end

  @services [
    github: {"GitHub", ~w(github.com)},
    mastodon: {"Mastodon", ~w(mastodon.social mstdn.jp fosstodon.org hachyderm.io pawoo.net)},
    bluesky: {"Bluesky", ~w(bsky.app)},
    x: {"X", ~w(x.com twitter.com)},
    facebook: {"Facebook", ~w(facebook.com)},
    instagram: {"Instagram", ~w(instagram.com)},
    linkedin: {"LinkedIn", ~w(linkedin.com)},
    youtube: {"YouTube", ~w(youtube.com)}
  ]

  def services, do: Keyword.keys(@services)

  def changeset(link, attrs) do
    link
    |> cast(attrs, [:label, :url])
    |> update_change(:url, &default_to_https/1)
    |> validate_required([:url])
    |> validate_length(:label, max: 50)
    |> validate_length(:url, max: 500)
    |> validate_change(:url, fn :url, url ->
      if web_address?(url),
        do: [],
        else: [url: "must be a web address, such as https://example.com/me"]
    end)
  end

  # "javascript:" and the like are left as they are, for the check to refuse.
  defp default_to_https(nil), do: nil

  defp default_to_https(url) do
    url = String.trim(url)
    if url == "" or url =~ ~r/\A[a-z][a-z0-9+.-]*:/i, do: url, else: "https://" <> url
  end

  defp web_address?(url) do
    case URI.new(url) do
      {:ok, %URI{scheme: scheme, host: host, userinfo: nil}}
      when scheme in ["http", "https"] and is_binary(host) ->
        host =~ ~r/[^.]\.[^.]/

      _ ->
        false
    end
  end

  @doc "The well-known service a link goes to, or `nil` for any other site."
  def service(%__MODULE__{url: url}) do
    host = host(url)

    Enum.find_value(@services, mastodon_server(host), fn {service, {_name, hosts}} ->
      if host in hosts, do: service
    end)
  end

  # Anyone can run a Mastodon server; this catches the ones named like one.
  defp mastodon_server("mastodon." <> _), do: :mastodon
  defp mastodon_server("mstdn." <> _), do: :mastodon
  defp mastodon_server(_host), do: nil

  @doc "What to call a link: its label, or else its service or site."
  def name(%__MODULE__{label: label}) when label not in [nil, ""], do: label

  def name(%__MODULE__{} = link) do
    case service(link) do
      nil -> host(link.url)
      service -> @services |> Keyword.fetch!(service) |> elem(0)
    end
  end

  defp host(url) do
    (URI.parse(url).host || "") |> String.downcase() |> String.replace_prefix("www.", "")
  end
end
