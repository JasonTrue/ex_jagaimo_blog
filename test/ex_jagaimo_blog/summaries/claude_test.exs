defmodule ExJagaimoBlog.Summaries.ClaudeTest do
  use ExUnit.Case, async: true

  alias ExJagaimoBlog.Summaries.Claude

  @post %{title: "Title", text: "Body"}

  defp respond(status, body) do
    test_pid = self()

    fn request, _finch, _opts ->
      send(test_pid, {:request, request})
      {:ok, %Finch.Response{status: status, body: Jason.encode!(body)}}
    end
  end

  defp success(text) do
    respond(200, %{
      "stop_reason" => "end_turn",
      "content" => [
        %{"type" => "thinking", "thinking" => "", "signature" => "sig"},
        %{"type" => "text", "text" => text}
      ]
    })
  end

  defp error(type), do: %{"error" => %{"type" => type, "message" => "some detail"}}

  defp headers(request),
    do: Map.new(request.headers, fn {k, v} -> {String.downcase(k), v} end)

  test "anthropic: calls the Claude API directly with the api key" do
    assert {:ok, "A summary."} =
             Claude.summarize("anthropic", @post, 130, success("A summary."))

    assert_received {:request, request}

    assert {request.scheme, request.host, request.path} ==
             {:https, "api.anthropic.com", "/v1/messages"}

    assert headers(request)["x-api-key"] == "test-anthropic-key"
    refute Map.has_key?(headers(request), "authorization")
  end

  test "aws: calls Claude Platform on AWS, SigV4-signed and scoped to the workspace" do
    assert {:ok, "A summary."} =
             Claude.summarize("aws", @post, 130, success("A summary."))

    assert_received {:request, request}
    assert request.host == "aws-external-anthropic.us-west-2.api.aws"
    assert request.path == "/v1/messages"

    headers = headers(request)
    assert headers["anthropic-workspace-id"] == "wrkspc_test"
    assert headers["authorization"] =~ ~r"^AWS4-HMAC-SHA256 "
    assert headers["authorization"] =~ "/us-west-2/aws-external-anthropic/aws4_request"
    refute Map.has_key?(headers, "x-api-key")
  end

  test "both providers send the same request body" do
    bodies =
      for provider <- ~w(anthropic aws) do
        Claude.summarize(provider, %{title: "じゃがいも", text: "本文"}, 130, success("要約"))
        assert_received {:request, request}
        Jason.decode!(request.body)
      end

    assert [body, body] = bodies
    assert body["model"] == "claude-sonnet-5-6"
    assert [%{"role" => "user", "content" => content}] = body["messages"]
    assert content =~ "じゃがいも"
    assert content =~ "本文"
    assert content =~ "at most 130 characters"
  end

  defp sent_body(post) do
    Claude.summarize("anthropic", post, 130, success("ok"))
    assert_received {:request, request}
    Jason.decode!(request.body)
  end

  test "asks for the author's own voice and says who they are" do
    author = %{author_name: "Potato Fan", author_bio: "I grow potatoes."}
    body = sent_body(Map.merge(@post, author))

    assert body["system"] =~ "first person"
    assert [%{"content" => content}] = body["messages"]
    assert content =~ "<author_name>Potato Fan</author_name>"
    assert content =~ "<author_biography>I grow potatoes.</author_biography>"
  end

  test "says when the post was created and published" do
    dates = %{created_on: ~D[2007-01-26], published_on: ~D[2007-01-27]}
    assert [%{"content" => content}] = sent_body(Map.merge(@post, dates))["messages"]

    assert content =~ "<created>2007-01-26</created>"
    assert content =~ "<published>2007-01-27</published>"

    assert [%{"content" => content}] = sent_body(@post)["messages"]
    refute content =~ "<created>"
    refute content =~ "<published>"
  end

  test "asks Sonnet for the author's own words" do
    body = sent_body(@post)
    assert body["model"] == "claude-sonnet-5-6"
    assert body["output_config"] == %{"effort" => "medium"}
    assert body["system"] =~ "author's own words"
  end

  test "asks for complete sentences and no guesses" do
    system = sent_body(@post)["system"]
    assert system =~ "complete sentence"
    assert system =~ "Don't guess"
  end

  test "leaves out author details that are missing" do
    assert [%{"content" => content}] =
             sent_body(Map.merge(@post, %{author_name: "Potato Fan", author_bio: nil}))[
               "messages"
             ]

    assert content =~ "Potato Fan"
    refute content =~ "author_biography"

    assert [%{"content" => content}] = sent_body(@post)["messages"]
    refute content =~ "author_"
  end

  test "a reply with notes after the description is tried again, not used" do
    reply = "I grow potatoes.\n\nLet me count characters: 16."

    assert {:error, {:retry, _reason}} =
             Claude.summarize("anthropic", @post, 130, success(reply))
  end

  test "temporary failures can be retried" do
    for status <- [408, 429, 500, 529] do
      assert {:error, {:retry, _}} =
               Claude.summarize(
                 "anthropic",
                 @post,
                 130,
                 respond(status, error("overloaded_error"))
               )
    end

    failing = fn _request, _finch, _opts -> {:error, %Mint.TransportError{reason: :timeout}} end
    assert {:error, {:retry, _}} = Claude.summarize("anthropic", @post, 130, failing)
  end

  test "a rejected request is permanent and says why" do
    for status <- [400, 401, 403] do
      assert {:error, {:permanent, reason}} =
               Claude.summarize("aws", @post, 130, respond(status, error("permission_error")))

      assert reason =~ "permission_error"
      assert reason =~ "some detail"
    end
  end

  test "a non-JSON error body doesn't crash" do
    html = fn _request, _finch, _opts ->
      {:ok, %Finch.Response{status: 403, body: "<html>Forbidden</html>"}}
    end

    assert {:error, {:permanent, "HTTP 403"}} = Claude.summarize("aws", @post, 130, html)
  end

  test "a refused, truncated or empty response is not used as a summary" do
    for body <- [
          %{"stop_reason" => "refusal", "content" => []},
          %{
            "stop_reason" => "max_tokens",
            "content" => [%{"type" => "text", "text" => "Half a"}]
          },
          %{"stop_reason" => "end_turn", "content" => []}
        ] do
      assert {:error, {:permanent, _}} =
               Claude.summarize("anthropic", @post, 130, respond(200, body))
    end
  end
end
