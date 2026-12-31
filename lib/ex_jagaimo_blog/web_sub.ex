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
  """
  def ping_async(topic_urls) when is_list(topic_urls) do
    if enabled?(), do: Task.start(fn -> Enum.each(topic_urls, &ping/1) end)
    :ok
  end

  @doc """
  Synchronously publishes a single topic url to the hub. `request_fn`
  defaults to `config :ex_jagaimo_blog, :websub_request_fn` (itself
  defaulting to `Finch.request/2`), so tests can inject a fake responder
  instead of making a real HTTP call.
  """
  def ping(
        topic_url,
        request_fn \\ Application.get_env(:ex_jagaimo_blog, :websub_request_fn, &Finch.request/2)
      ) do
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
end
