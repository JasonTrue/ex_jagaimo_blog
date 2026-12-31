defmodule ExJagaimoBlog.WebSubTest do
  use ExUnit.Case

  alias ExJagaimoBlog.WebSub

  describe "ping/2" do
    test "POSTs hub.mode=publish and hub.topic to the hub url" do
      test_pid = self()

      fake_request = fn %Finch.Request{method: method, host: host, path: path, body: body},
                        pool ->
        send(test_pid, {:request, method, host, path, body, pool})
        {:ok, %Finch.Response{status: 204, body: ""}}
      end

      assert :ok = WebSub.ping("https://blog.example.com/feed.atom", fake_request)

      assert_received {:request, "POST", "websubhub.com", "/hub", body,
                       ExJagaimoBlog.WebSub.Finch}

      assert body =~ "hub.mode=publish"
      assert body =~ "hub.topic=" <> URI.encode_www_form("https://blog.example.com/feed.atom")
    end

    test "returns an error tuple for a non-2xx response" do
      fake_request = fn _request, _pool -> {:ok, %Finch.Response{status: 500, body: "boom"}} end

      assert {:error, {500, "boom"}} =
               WebSub.ping("https://blog.example.com/feed.atom", fake_request)
    end

    test "returns an error tuple when the request itself fails" do
      fake_request = fn _request, _pool -> {:error, %Mint.TransportError{reason: :timeout}} end

      assert {:error, %Mint.TransportError{reason: :timeout}} =
               WebSub.ping("https://blog.example.com/feed.atom", fake_request)
    end
  end

  describe "ping_async/1" do
    setup do
      on_exit(fn ->
        Application.delete_env(:ex_jagaimo_blog, ExJagaimoBlog.WebSub)
        Application.delete_env(:ex_jagaimo_blog, :websub_request_fn)
      end)
    end

    test "pings every topic url when enabled" do
      Application.put_env(:ex_jagaimo_blog, ExJagaimoBlog.WebSub, enabled: true)
      test_pid = self()

      Application.put_env(:ex_jagaimo_blog, :websub_request_fn, fn %Finch.Request{body: body},
                                                                   _pool ->
        send(test_pid, {:pinged, body})
        {:ok, %Finch.Response{status: 204, body: ""}}
      end)

      urls = ["https://a.example.com/feed.atom", "https://a.example.com/archive.atom"]
      assert :ok = WebSub.ping_async(urls)

      assert_receive {:pinged, body_a}, 500
      assert_receive {:pinged, body_b}, 500

      pinged_urls =
        for body <- [body_a, body_b] do
          %{"hub.topic" => topic} = URI.decode_query(body)
          topic
        end

      assert Enum.sort(pinged_urls) == Enum.sort(urls)
    end

    test "no-ops when disabled" do
      Application.put_env(:ex_jagaimo_blog, ExJagaimoBlog.WebSub, enabled: false)
      test_pid = self()

      Application.put_env(:ex_jagaimo_blog, :websub_request_fn, fn _request, _pool ->
        send(test_pid, :should_not_happen)
        {:ok, %Finch.Response{status: 204, body: ""}}
      end)

      assert :ok = WebSub.ping_async(["https://a.example.com/feed.atom"])
      refute_receive :should_not_happen, 200
    end
  end
end
