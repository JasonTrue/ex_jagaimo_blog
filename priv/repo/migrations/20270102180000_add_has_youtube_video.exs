defmodule ExJagaimoBlog.Repo.Migrations.AddHasYoutubeVideo do
  use Ecto.Migration

  @player ~S"<iframe[^>]+youtube(-nocookie)?\.com/embed/"

  def change do
    for {table, html} <- [posts: "story", pages: "body", users: "bio"] do
      alter table(table) do
        add :has_youtube_video, :boolean, null: false, default: false
      end

      execute "UPDATE #{table} SET has_youtube_video = true WHERE #{html} ~* '#{@player}'", ""
    end

    for table <- [:posts, :pages] do
      create index(table, [:blog_id],
               where: "has_youtube_video",
               name: "#{table}_with_youtube_video_index"
             )
    end
  end
end
