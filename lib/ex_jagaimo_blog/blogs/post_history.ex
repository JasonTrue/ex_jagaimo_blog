defmodule ExJagaimoBlog.Blogs.PostHistory do
  @moduledoc """
  Keeps every version of a post's title, story and summary, the current one
  included. Autosaves by the same person within a few minutes share a version.
  """
  import Ecto.Query

  alias ExJagaimoBlog.Blogs.Post
  alias ExJagaimoBlog.Blogs.PostRevision
  alias ExJagaimoBlog.Repo

  @content [:title, :story, :summary]
  @autosave_minutes 5

  @doc "A post's versions, newest first."
  def list(%Post{id: post_id}) do
    from(r in PostRevision, where: r.post_id == ^post_id, order_by: [desc: r.id], preload: :user)
    |> Repo.all()
  end

  def get!(%Post{id: post_id}, id),
    do: PostRevision |> Repo.get_by!(id: id, post_id: post_id) |> Repo.preload(:user)

  @doc "Whether the post still says exactly what this version does."
  def current?(%PostRevision{} = revision, %Post{} = post), do: same?(revision, post)

  @doc "The story of every version of a post."
  def stories(post_id) do
    Repo.all(
      from r in PostRevision,
        where: r.post_id == ^post_id and not is_nil(r.story),
        distinct: true,
        select: r.story
    )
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
        change(latest, Map.take(post, @content))
    end
  end

  defp latest(post_id) do
    Repo.one(
      from r in PostRevision, where: r.post_id == ^post_id, order_by: [desc: r.id], limit: 1
    )
  end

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
    %PostRevision{post_id: post.id}
    |> Ecto.Changeset.change(Map.take(post, @content))
    |> Ecto.Changeset.change(fields)
    |> Repo.insert!()
  end

  defp change(revision, fields), do: revision |> Ecto.Changeset.change(fields) |> Repo.update!()

  defp same?(a, b), do: Map.take(a, @content) == Map.take(b, @content)
  defp blank?(post), do: Enum.all?(@content, &(Map.get(post, &1) in [nil, ""]))
end
