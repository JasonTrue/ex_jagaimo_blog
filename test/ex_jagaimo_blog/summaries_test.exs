defmodule ExJagaimoBlog.SummariesTest do
  use ExJagaimoBlog.DataCase, async: true

  alias ExJagaimoBlog.Blogs
  alias ExJagaimoBlog.Settings
  alias ExJagaimoBlog.SocialCards
  alias ExJagaimoBlog.Summaries
  alias ExJagaimoBlog.Summaries.GenerateSummaryWorker

  defp use_provider(provider) do
    {:ok, _} =
      Settings.update_site_settings(Settings.get_site_settings(), %{summary_provider: provider})
  end

  # Process-scoped for the same reason as :aws_request_fn in DeleteImageWorkerTest.
  defp stub_claude(status \\ 200, text) do
    test_pid = self()

    Process.put(:claude_request_fn, fn request, _finch, _opts ->
      send(test_pid, {:claude_called, request.host})

      body = %{
        "stop_reason" => "end_turn",
        "content" => [%{"type" => "text", "text" => text}]
      }

      {:ok, %Finch.Response{status: status, body: Jason.encode!(body)}}
    end)
  end

  defp stub_claude_replies(replies) do
    test_pid = self()
    {:ok, agent} = Agent.start_link(fn -> replies end)

    Process.put(:claude_request_fn, fn request, _finch, _opts ->
      send(test_pid, {:claude_called, request.host})
      text = Agent.get_and_update(agent, fn [next | rest] -> {next, rest} end)

      body = %{"stop_reason" => "end_turn", "content" => [%{"type" => "text", "text" => text}]}
      {:ok, %Finch.Response{status: 200, body: Jason.encode!(body)}}
    end)
  end

  defp generated_description do
    post = insert(:post)
    assert :ok = run(post)
    SocialCards.description_for(Blogs.get_post!(post.id))
  end

  defp run(post), do: perform_job(GenerateSummaryWorker, %{post_id: post.id})

  describe "saving a post" do
    test "enqueues a summary when a provider is on" do
      use_provider("aws")
      {:ok, post} = Blogs.update_post(insert(:post), %{"title" => "New title"})
      assert_enqueued(worker: GenerateSummaryWorker, args: %{post_id: post.id})
    end

    test "doesn't when no provider is on" do
      {:ok, _} = Blogs.update_post(insert(:post), %{"title" => "New title"})
      refute_enqueued(worker: GenerateSummaryWorker)
    end

    test "doesn't when the author wrote a summary" do
      use_provider("aws")
      {:ok, _} = Blogs.update_post(insert(:post), %{"summary" => "Mine"})
      refute_enqueued(worker: GenerateSummaryWorker)
    end

    test "doesn't for an autosave, so unfinished drafts aren't sent anywhere" do
      use_provider("aws")
      {:ok, _} = Blogs.autosave_post(insert(:post), %{"title" => "Typing"})
      refute_enqueued(worker: GenerateSummaryWorker)
    end

    test "doesn't again when the content hasn't changed" do
      use_provider("aws")
      stub_claude("An AI summary.")
      post = insert(:post)
      assert :ok = run(post)

      {:ok, _} = Blogs.update_post(Blogs.get_post!(post.id), %{})
      refute_enqueued(worker: GenerateSummaryWorker)
    end
  end

  describe "GenerateSummaryWorker" do
    test "uses whichever provider the site settings select" do
      stub_claude("An AI summary.")

      for {provider, host} <- [
            {"aws", "aws-external-anthropic.us-west-2.api.aws"},
            {"anthropic", "api.anthropic.com"}
          ] do
        use_provider(provider)
        assert :ok = run(insert(:post, slug: "post-#{provider}"))
        assert_received {:claude_called, ^host}
      end
    end

    test "sends the author's name and biography as plain text, but not their email" do
      use_provider("anthropic")
      test_pid = self()
      user = insert(:user, name: "Potato Fan", bio: "<p>I grow <em>potatoes</em>.</p>")

      Process.put(:claude_request_fn, fn request, _finch, _opts ->
        send(test_pid, {:body, request.body})
        {:error, :stop_here}
      end)

      run(insert(:post, user: user))

      assert_received {:body, body}
      assert body =~ "Potato Fan"
      assert body =~ "I grow potatoes."
      refute body =~ user.email
    end

    test "stores the summary for the card without touching the manual field" do
      use_provider("anthropic")
      stub_claude("An AI\n summary.")
      post = insert(:post)
      assert :ok = run(post)

      post = Blogs.get_post!(post.id)
      assert post.summary == nil
      assert SocialCards.description_for(post) == "An AI summary."
    end

    test "asks again for a shorter summary when one is too long" do
      use_provider("anthropic")
      stub_claude_replies([String.duplicate("word ", 40), "A short summary."])
      assert generated_description() == "A short summary."
      assert_received {:claude_called, _}
      assert_received {:claude_called, _}
      refute_received {:claude_called, _}
    end

    test "ends a summary that stays too long at a complete sentence" do
      use_provider("anthropic")
      sentence = "This sentence is the part that fits on the card."
      long = sentence <> " " <> String.duplicate("word ", 40)
      stub_claude_replies([long, long])
      assert generated_description() == sentence
    end

    test "cuts a summary short only when it has no complete sentence that fits" do
      use_provider("anthropic")
      long = String.duplicate("word ", 40)
      stub_claude_replies([long, long])
      description = generated_description()
      assert String.length(description) <= 161
      assert description =~ "…"
    end

    test "makes no request when switched off, deleted or manually summarized meanwhile" do
      stub_claude("An AI summary.")
      assert {:cancel, _} = run(insert(:post))

      use_provider("aws")
      assert :ok = run(%{id: 0})
      assert :ok = run(insert(:post, slug: "manual", summary: "Mine"))
      assert :ok = run(insert(:post, slug: "a-draft", status: "draft"))
      refute_received {:claude_called, _}
    end

    test "retries a temporary failure and cancels a permanent one" do
      use_provider("aws")
      post = insert(:post)

      stub_claude(529, "")
      assert {:error, _} = run(post)

      stub_claude(403, "")
      assert {:cancel, _} = run(post)
    end
  end

  describe "configured?/2" do
    test "needs the selected provider's own credentials" do
      assert Summaries.configured?("none", [])
      refute Summaries.configured?("anthropic", aws_workspace_id: "wrkspc_x")
      assert Summaries.configured?("anthropic", api_key: "key")
      refute Summaries.configured?("aws", api_key: "key", aws_workspace_id: "")
      assert Summaries.configured?("aws", aws_workspace_id: "wrkspc_x")
    end
  end
end
