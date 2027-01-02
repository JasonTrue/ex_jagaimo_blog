defmodule ExJagaimoBlog.Repo.Migrations.AddHasYoutubeVideo do
  use Ecto.Migration

  @player ~S"<iframe[^>]+youtube(-nocookie)?\.com/embed/"

  def change do
    for {table, html} <- [posts: "story", pages: "body"] do
      alter table(table) do
        add :has_youtube_video, :boolean, null: false, default: false
      end

      create index(table, [:blog_id],
               where: "has_youtube_video",
               name: "#{table}_with_youtube_video_index"
             )

      execute "UPDATE #{table} SET has_youtube_video = true WHERE #{html} ~* '#{@player}'", ""
    end
  end
end
