defmodule ExJagaimoBlog.Summaries do
  @moduledoc """
  AI-generated social card descriptions for published posts.

  Which provider is used, if any, is the site-wide `summary_provider` setting
  (see `ExJagaimoBlog.Settings`), read on every use so a switch takes effect
  without a restart. Credentials come from the environment (see
  `config/runtime.exs`). Without a generated summary the card falls back to the
  start of the story (see `ExJagaimoBlog.SocialCards.description_for/1`).
  """

  import Ecto.Query

  alias ExJagaimoBlog.Blogs.Post
  alias ExJagaimoBlog.Repo
  alias ExJagaimoBlog.Settings
  alias ExJagaimoBlog.SocialCards
  alias ExJagaimoBlog.Summaries.Claude
  alias ExJagaimoBlog.Summaries.GenerateSummaryWorker

  def config, do: Application.get_env(:ex_jagaimo_blog, __MODULE__, [])

  @doc "Whether `provider` has the credentials it needs on this server."
  def configured?(provider, config \\ config())
  def configured?("none", _config), do: true
  def configured?("anthropic", config), do: config[:api_key] not in [nil, ""]
  def configured?("aws", config), do: config[:aws_workspace_id] not in [nil, ""]

  @doc "Queues a summary for `post` if a provider is on and the post needs one."
  def enqueue(%Post{} = post) do
    if needs_summary?(post) and provider() != "none" do
      %{post_id: post.id} |> GenerateSummaryWorker.new() |> Oban.insert()
    end

    :ok
  end

  @doc """
  Queues a summary for every published post that needs one, newest first, or
  for only the first `:limit` of them. Returns how many were queued, not
  counting posts already waiting in the queue, so it's safe to run again.

  Run it with `rpc` in the live app: `eval` would start a second copy of the app
  that picks up jobs and then exits partway through them.
  """
  def enqueue_missing(opts \\ []) do
    if provider() == "none" do
      {:error, :turned_off}
    else
      from(p in Post,
        where: p.status == "published" and (is_nil(p.summary) or p.summary == ""),
        order_by: [desc: p.publish_at, desc: p.id]
      )
      |> Repo.all()
      |> Enum.filter(&needs_summary?/1)
      |> limit_to(opts[:limit])
      |> Enum.count(&newly_queued?/1)
      |> then(&{:ok, &1})
    end
  end

  defp limit_to(posts, nil), do: posts
  defp limit_to(posts, limit), do: Enum.take(posts, limit)

  defp newly_queued?(post) do
    {:ok, job} = %{post_id: post.id} |> GenerateSummaryWorker.new() |> Oban.insert()
    not job.conflict?
  end

  @doc "Generates and stores a summary now, if the post still needs one."
  def generate(%Post{} = post) do
    if needs_summary?(post), do: generate_with(provider(), post), else: :ok
  end

  defp generate_with("none", _post), do: {:error, {:permanent, "summaries are turned off"}}

  defp generate_with(provider, post) do
    with {:ok, text} <- request_summary(provider, post) do
      # update_all leaves updated_at alone: the post's own content didn't change.
      Repo.update_all(from(p in Post, where: p.id == ^post.id),
        set: [
          generated_summary: SocialCards.fit_sentences(text) || SocialCards.truncate_text(text),
          generated_summary_digest: SocialCards.content_digest(post)
        ]
      )

      :ok
    end
  end

  # Claude only aims for a length, so ask once more for less if it overshoots.
  defp request_summary(provider, post) do
    author = Repo.preload(post, :user).user

    details = %{
      title: post.title,
      text: SocialCards.plain_text(post.story),
      author_name: author && author.name,
      author_bio: author && SocialCards.plain_text(author.bio),
      created_on: post.inserted_at && DateTime.to_date(post.inserted_at),
      published_on: post.publish_at && DateTime.to_date(Post.local_publish_at(post))
    }

    with {:ok, text} <- Claude.summarize(provider, details, 130) do
      if SocialCards.fits?(text),
        do: {:ok, text},
        else: Claude.summarize(provider, details, 80)
    end
  end

  defp needs_summary?(post) do
    post.status == "published" and post.summary in [nil, ""] and
      SocialCards.plain_text(post.story) != nil and
      post.generated_summary_digest != SocialCards.content_digest(post)
  end

  defp provider, do: Settings.get_site_settings().summary_provider
end
