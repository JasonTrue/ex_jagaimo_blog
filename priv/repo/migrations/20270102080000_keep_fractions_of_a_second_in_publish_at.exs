defmodule ExJagaimoBlog.Repo.Migrations.KeepFractionsOfASecondInPublishAt do
  use Ecto.Migration

  # The legacy database already stores these, so this only changes databases
  # built from our migrations, and lets tests see what the live site sees.
  def up do
    execute "ALTER TABLE posts ALTER COLUMN publish_at TYPE timestamp"
  end

  # Going back would round the legacy posts' times.
  def down, do: :ok
end
