defmodule ExJagaimoBlog.EncryptedBinary do
  @moduledoc """
  An Ecto.Type for a string field that's encrypted at rest via
  `ExJagaimoBlog.Crypto`, e.g. a per-blog S3 secret access key. The
  underlying column should be `:binary`.
  """

  use Ecto.Type

  alias ExJagaimoBlog.Crypto

  @impl true
  def type, do: :binary

  @impl true
  def cast(value) when is_binary(value), do: {:ok, value}
  def cast(_value), do: :error

  @impl true
  def load(encrypted) when is_binary(encrypted), do: {:ok, Crypto.decrypt(encrypted)}

  @impl true
  def dump(value) when is_binary(value), do: {:ok, Crypto.encrypt(value)}
  def dump(_value), do: :error
end
