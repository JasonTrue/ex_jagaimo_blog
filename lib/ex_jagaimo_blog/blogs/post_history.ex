defmodule ExJagaimoBlog.Blogs.PostHistory do
  @moduledoc """
  Keeps every version of a post's title, story and summary, the current one
  included. Autosaves by the same person within a few minutes share a version.

  The newest version is stored in full, and older ones as the difference from
  the next newer one.
  """
  import Ecto.Query

  alias ExJagaimoBlog.Blogs.Post
  alias ExJagaimoBlog.Blogs.PostRevision
  alias ExJagaimoBlog.Images
  alias ExJagaimoBlog.Repo
  alias ExJagaimoBlog.TextDelta

  @content [:title, :story, :summary]
  @autosave_minutes 5
  @quiet_days 28

  @doc "A post's versions, newest first."
  def list(%Post{id: post_id}), do: post_id |> read() |> Repo.preload(:user)

  def get!(%Post{} = post, id) do
    revision = Repo.get_by!(PostRevision, id: id, post_id: post.id)
    post |> list() |> Enum.find(&(&1.id == revision.id))
  end

  @doc "Whether the post still says exactly what this version does."
  def current?(%PostRevision{} = revision, %Post{} = post), do: same?(revision, post)

  @doc "The story of every version of a post."
  def stories(post_id), do: post_id |> read() |> Enum.map(& &1.story) |> Enum.reject(&is_nil/1)

  @doc """
  For posts whose history has had no changes for four weeks, removes the
  autosaved versions, and the uploaded images that the post no longer uses.
  What a post says now is always kept.
  """
  def clean_up do
    cutoff = DateTime.add(DateTime.utc_now(), -@quiet_days, :day)

    from(r in PostRevision,
      group_by: r.post_id,
      having: max(r.updated_at) < ^cutoff,
      select: r.post_id
    )
    |> Repo.all()
    |> Enum.each(&clean_up(&1, cutoff))
  end

  defp clean_up(post_id, cutoff) do
    Repo.transaction(fn ->
      post = Repo.one(from p in Post, where: p.id == ^post_id, lock: "FOR UPDATE")

      if post && DateTime.compare(latest(post_id).updated_at, cutoff) == :lt do
        remove_autosaves(post_id)
        post = Repo.preload(post, :blog)
        Images.enqueue_unused_post_embeds(post.blog, [post.story || ""], post_id: post_id)
      end
    end)
  end

  defp remove_autosaves(post_id) do
    [newest | older] = read(post_id)
    {saved, autosaved} = Enum.split_with(older, & &1.saved)

    if autosaved != [] do
      ids = Enum.map(autosaved, & &1.id)
      Repo.delete_all(from r in PostRevision, where: r.id in ^ids)

      [newest | saved]
      |> Enum.zip(saved)
      |> Enum.each(fn {newer, older} -> compress(older, newer.story) end)
    end
  end

  # Newest first, each with its story.
  defp read(post_id, limit \\ nil) do
    from(r in PostRevision, where: r.post_id == ^post_id, order_by: [desc: r.id], limit: ^limit)
    |> Repo.all()
    |> Enum.map_reduce(nil, fn revision, newer_story ->
      story =
        case revision.story_delta do
          nil -> revision.story
          %{"changes" => changes} -> TextDelta.apply(newer_story || "", changes)
        end

      {%{revision | story: story}, story}
    end)
    |> elem(0)
  end

  defp compress(nil, _newer_story), do: :ok
  defp compress(%{story: nil}, _newer_story), do: :ok

  defp compress(%{id: id, story: story}, newer_story) do
    changes = TextDelta.diff(newer_story || "", story)

    fields =
      if byte_size(Jason.encode!(changes)) < byte_size(story),
        do: [story: nil, story_delta: %{"changes" => changes}],
        else: [story: story, story_delta: nil]

    Repo.update_all(from(r in PostRevision, where: r.id == ^id), set: fields)
  end

  @doc """
  Updates a post with `changeset` and records the result as a version. Pass
  `saved: false` for an autosave, and whoever made the change as `user`.
  """
  def update(%Ecto.Changeset{data: %Post{id: post_id}} = changeset, opts) do
    Repo.transaction(fn ->
      # Saves of the same post wait for each other here, so that each one
      # compares itself with the version before it.
      before = Repo.one!(from p in Post, where: p.id == ^post_id, lock: "FOR UPDATE")

      case Repo.update(changeset) do
        {:ok, post} ->
          record(before, post, opts)
          post

        {:error, changeset} ->
          Repo.rollback(changeset)
      end
    end)
  end

  defp record(before, post, opts) do
    user_id = opts[:user] && opts[:user].id
    saved = Keyword.fetch!(opts, :saved)
    latest = latest(post.id)

    cond do
      same?(before, post) ->
        if saved && latest && !latest.saved && same?(latest, post),
          do: change(latest, saved: true)

      saved || !continues?(latest, before, user_id) ->
        unless blank?(before) || (latest && same?(latest, before)), do: insert_before(before)
        insert(post, user_id: user_id, saved: saved)

      true ->
        older = post.id |> read(2) |> Enum.at(1)
        change(latest, Map.take(post, @content))
        compress(older, post.story)
    end
  end

  defp latest(post_id), do: post_id |> read(1) |> List.first()

  defp continues?(nil, _before, _user_id), do: false

  defp continues?(latest, before, user_id) do
    !latest.saved && latest.user_id == user_id && same?(latest, before) &&
      DateTime.diff(DateTime.utc_now(), latest.inserted_at, :minute) < @autosave_minutes
  end

  # Something the history doesn't have yet: a post from before it was kept, or
  # a change made outside the editor.
  defp insert_before(before) do
    time = DateTime.truncate(before.updated_at, :second)
    insert(before, saved: true, inserted_at: time, updated_at: time)
  end

  defp insert(post, fields) do
    previous = latest(post.id)

    %PostRevision{post_id: post.id}
    |> Ecto.Changeset.change(Map.take(post, @content))
    |> Ecto.Changeset.change(fields)
    |> Repo.insert!()

    compress(previous, post.story)
  end

  defp change(revision, fields), do: revision |> Ecto.Changeset.change(fields) |> Repo.update!()

  defp same?(a, b), do: Map.take(a, @content) == Map.take(b, @content)
  defp blank?(post), do: Enum.all?(@content, &(Map.get(post, &1) in [nil, ""]))
end
