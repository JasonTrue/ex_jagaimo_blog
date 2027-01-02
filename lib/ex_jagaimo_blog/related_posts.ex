defmodule ExJagaimoBlog.RelatedPosts do
  @moduledoc """
  Finds posts on the same blog that are about similar things, by comparing the
  words in their text, titles and tags. The rarer a word is across all posts,
  the more it counts (TF-IDF with cosine similarity).

  The matches are worked out in the background and stored, so showing a post
  only reads them.
  """
  import Ecto.Query

  alias ExJagaimoBlog.Blogs.Post
  alias ExJagaimoBlog.RelatedPosts.RefreshWorker
  alias ExJagaimoBlog.Repo

  @limit 4
  @min_score 0.12
  # How many mentions in the text a word in the title, or a tag, is worth.
  @title_weight 3
  @tag_weight 3
  # A word in more than this share of posts says nothing about any of them.
  @common 0.4

  @doc "The published posts most like the given one, closest first."
  def list(%Post{id: id}), do: list(id)

  def list(id) do
    Repo.all(
      from p in Post,
        join: r in "related_posts",
        on: r.related_post_id == p.id,
        where: r.post_id == ^id and p.status == "published",
        order_by: [desc: r.score, desc: p.publish_at],
        select: struct(p, [:id, :slug, :title, :publish_at, :time_zone])
    )
  end

  @doc "The ids of those of `posts` that have related posts."
  def ids_with_any(posts) do
    ids = Enum.map(posts, & &1.id)

    Repo.all(
      from r in "related_posts",
        join: p in Post,
        on: p.id == r.related_post_id,
        where: r.post_id in ^ids and p.status == "published",
        distinct: true,
        select: r.post_id
    )
  end

  @doc "Refreshes the matches shortly, once for any other changes made meanwhile."
  def refresh_soon, do: %{} |> RefreshWorker.new(schedule_in: 60) |> Oban.insert()

  @doc "Works out every post's matches again."
  def refresh do
    posts =
      Repo.all(
        from p in Post,
          where: p.status == "published" and not is_nil(p.publish_at),
          preload: :tags
      )

    rows = posts |> Enum.map(&{&1.id, &1.blog_id, count_terms(&1)}) |> match()

    {:ok, _} =
      Repo.transaction(fn ->
        # Posts deleted since they were read can't be referred to.
        ids = MapSet.new(Repo.all(from p in Post, select: p.id, lock: "FOR KEY SHARE"))
        Repo.delete_all("related_posts")

        rows
        |> Enum.filter(&(&1.post_id in ids and &1.related_post_id in ids))
        |> Enum.chunk_every(1000)
        |> Enum.each(&Repo.insert_all("related_posts", &1))
      end)

    :ok
  end

  defp match(posts) do
    vectors = weigh(posts)
    index = index_by_term(vectors)

    Enum.flat_map(vectors, fn {{id, blog_id}, vector} ->
      vector
      |> scores(index)
      |> Enum.filter(fn {{other_id, other_blog_id}, score} ->
        other_id != id and other_blog_id == blog_id and score >= @min_score
      end)
      |> Enum.sort_by(fn {_post, score} -> score end, :desc)
      |> Enum.take(@limit)
      |> Enum.map(fn {{other_id, _}, score} ->
        %{post_id: id, related_post_id: other_id, score: score}
      end)
    end)
  end

  defp weigh(posts) do
    total = length(posts)

    used_in =
      posts |> Enum.flat_map(fn {_, _, counts} -> Map.keys(counts) end) |> Enum.frequencies()

    for {id, blog_id, counts} <- posts do
      weights =
        for {term, count} <- counts, used_in[term] > 1, used_in[term] < total * @common do
          {term, (1 + :math.log(count)) * :math.log(total / used_in[term])}
        end

      length =
        weights |> Enum.map(fn {_, weight} -> weight * weight end) |> Enum.sum() |> :math.sqrt()

      {{id, blog_id}, Enum.map(weights, fn {term, weight} -> {term, weight / length} end)}
    end
  end

  defp index_by_term(vectors) do
    Enum.group_by(
      for({post, vector} <- vectors, {term, weight} <- vector, do: {term, {post, weight}}),
      &elem(&1, 0),
      &elem(&1, 1)
    )
  end

  defp scores(vector, index) do
    for {term, weight} <- vector, {post, other_weight} <- index[term], reduce: %{} do
      scores -> Map.update(scores, post, weight * other_weight, &(&1 + weight * other_weight))
    end
  end

  defp count_terms(post) do
    counts = post.story |> text() |> terms() |> Enum.frequencies()

    counts =
      Enum.reduce(terms(post.title || ""), counts, fn term, counts ->
        Map.update(counts, term, @title_weight, &(&1 + @title_weight))
      end)

    Enum.reduce(post.tags, counts, &Map.put(&2, {:tag, &1.id}, @tag_weight))
  end

  defp text(story) do
    case Floki.parse_fragment(story || "") do
      {:ok, document} -> Floki.text(document, sep: " ")
      {:error, _reason} -> ""
    end
  end

  defp terms(text) do
    text = String.downcase(text)

    words =
      for [word] <- Regex.scan(~r/\p{Latin}[\p{Latin}']{2,}/u, text),
          do: String.replace_suffix(word, "s", "")

    words ++ japanese_terms(text)
  end

  # Japanese doesn't put spaces between words, so pairs of characters stand in
  # for them. Runs of only hiragana are mostly grammar.
  defp japanese_terms(text) do
    for [run] <- Regex.scan(~r/[\p{Han}\p{Katakana}\p{Hiragana}ー]{2,}/u, text),
        not Regex.match?(~r/^\p{Hiragana}+$/u, run),
        characters = String.graphemes(run),
        {first, second} <- Enum.zip(characters, tl(characters)),
        do: first <> second
  end
end
