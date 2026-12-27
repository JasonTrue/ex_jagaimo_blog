defmodule ExJagaimoBlog.Repo.Migrations.ConfirmHiromiAndJason do
  use Ecto.Migration

  @emails ["jason@yuzuten.com", "mamiya_jp@hotmail.com"]

  def up do
    execute """
    UPDATE users SET confirmed_at = '2010-01-01 00:00:00'
    WHERE email IN ('#{Enum.join(@emails, "','")}')
    """
  end

  def down do
    execute """
    UPDATE users SET confirmed_at = NULL
    WHERE email IN ('#{Enum.join(@emails, "','")}')
    """
  end
end
