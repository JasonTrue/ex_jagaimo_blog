defmodule ExJagaimoBlogWeb.CommentList do
  @moduledoc """
  The comments on a post.
  """
  use ExJagaimoBlogWeb, :html

  alias ExJagaimoBlog.Comments.Comment
  alias ExJagaimoBlog.Comments.CommentHTML

  attr :comments, :list, required: true
  attr :can_manage, :boolean, default: false

  def comment_list(assigns) do
    ~H"""
    <section
      :if={@comments != []}
      data-comments
      aria-labelledby="comments"
      class="pt-6 mt-6 border-t border-base-300"
    >
      <h2 id="comments" class="text-xl font-bold pb-4">{gettext("Comments")}</h2>
      <ol class="space-y-6">
        <li :for={comment <- @comments} id={"comment-#{comment.id}"} class="wrap-anywhere">
          <p class="pb-1">
            <span class="font-bold">{Comment.author_name(comment) || gettext("Anonymous")}</span>
            <span class="text-sm text-base-content/70">
              &middot; {Timex.format!(comment.inserted_at, "{Mfull} {D}, {YYYY}")}
            </span>
          </p>
          <div class="prose max-w-none dark:prose-invert">
            {raw(CommentHTML.clean(comment.comment))}
          </div>
          <p :if={@can_manage} class="flex flex-wrap items-center gap-2 pt-2 text-sm">
            <.link
              :if={comment.status == "approved"}
              href={~p"/comments/#{comment}/hide"}
              method="put"
              class="btn btn-sm"
            >
              {gettext("Hide")}
            </.link>
            <span :if={comment.status != "approved"}>{gettext("Only authors can see this.")}</span>
            <.link
              :if={comment.status != "approved"}
              href={~p"/comments/#{comment}/approve"}
              method="put"
              class="btn btn-sm"
            >
              {gettext("Show to everyone")}
            </.link>
          </p>
        </li>
      </ol>
    </section>
    """
  end
end
