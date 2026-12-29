defmodule ExJagaimoBlog.EncryptedBinaryTest do
  use ExUnit.Case, async: true

  alias ExJagaimoBlog.EncryptedBinary

  test "type/0 is :binary" do
    assert EncryptedBinary.type() == :binary
  end

  test "cast/1 passes a string through unchanged" do
    assert EncryptedBinary.cast("a-secret") == {:ok, "a-secret"}
  end

  test "cast/1 rejects non-strings" do
    assert EncryptedBinary.cast(123) == :error
  end

  test "dump/1 then load/1 round-trips the original plaintext" do
    {:ok, dumped} = EncryptedBinary.dump("a-secret")
    assert EncryptedBinary.load(dumped) == {:ok, "a-secret"}
  end

  test "dump/1 does not store the plaintext verbatim" do
    {:ok, dumped} = EncryptedBinary.dump("a-secret")
    refute dumped == "a-secret"
  end
end
