defmodule ExJagaimoBlog.WebSub do
  @moduledoc """
  Notifies a public WebSub hub (https://websubhub.com/) that a feed's
  content changed, so WebSub-aware subscribers get pushed the update
  instead of waiting for their next poll of /feed.atom or /archive.atom.
  See the `rel="hub"` link advertised by those feeds' own templates
  (`feed.atom.eex`/`archive_feed.atom.eex`).
  """

  @hub_url "https://websubhub.com/hub"

  @doc "The hub url advertised in feed templates and pinged by ping/2."
  def hub_url, do: @hub_url

  @doc """
  Fire-and-forget: pings the hub once per url in `topic_urls`, in an
  unlinked task so a slow/unreachable hub never blocks or fails a post
  save. No-ops when disabled (see config/test.exs, config/dev.exs).

  `request_fn` is resolved once, synchronously, in the caller -- not
  lazily re-read from `config :ex_jagaimo_blog, :websub_request_fn`
  inside the spawned task each time `ping/2` runs. A late-scheduled
  task from a previous test reading that *global* config at execution
  time, after a later test has already overwritten it, was a real
  cross-test race (a slow task delivering its completion message into
  a different test's mailbox); capturing it up front in the task's
  closure instead means a stray leftover task keeps using its own
  test's (now-dead) callback, never another test's.
  """
  def ping_async(topic_urls, request_fn \\ default_request_fn()) when is_list(topic_urls) do
    if enabled?(), do: Task.start(fn -> Enum.each(topic_urls, &ping(&1, request_fn)) end)
    :ok
  end

  @doc "Tells the hub that `blog`'s feeds have changed, as `ping_async/2`."
  def ping_feeds_async(%{host: host}) when host not in [nil, ""] do
    # Readers that subscribed before the feeds linked to themselves over https
    # are still listening on the http address.
    ping_async(
      for scheme <- ~w(https http),
          feed <- ~w(feed archive),
          do: "#{scheme}://#{host}/#{feed}.atom"
    )
  end

  def ping_feeds_async(_blog), do: :ok

  @doc """
  Synchronously publishes a single topic url to the hub. `request_fn`
  defaults to `config :ex_jagaimo_blog, :websub_request_fn` (itself
  defaulting to `Finch.request/2`), so tests can inject a fake responder
  instead of making a real HTTP call.
  """
  def ping(topic_url, request_fn \\ default_request_fn()) do
    body = URI.encode_query(%{"hub.mode" => "publish", "hub.topic" => topic_url})

    :post
    |> Finch.build(@hub_url, [{"content-type", "application/x-www-form-urlencoded"}], body)
    |> request_fn.(__MODULE__.Finch)
    |> handle_response()
  end

  defp handle_response({:ok, %Finch.Response{status: status}}) when status in 200..299,
    do: :ok

  defp handle_response({:ok, %Finch.Response{status: status, body: body}}),
    do: {:error, {status, body}}

  defp handle_response({:error, reason}), do: {:error, reason}

  defp enabled? do
    Application.get_env(:ex_jagaimo_blog, __MODULE__, []) |> Keyword.get(:enabled, true)
  end

  defp default_request_fn do
    Application.get_env(:ex_jagaimo_blog, :websub_request_fn, &Finch.request/2)
  end
end
