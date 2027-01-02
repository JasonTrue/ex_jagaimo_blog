defmodule ExJagaimoBlog.CryptoTest do
  use ExUnit.Case, async: true

  alias ExJagaimoBlog.Crypto

  describe "encrypt/1 and decrypt/1" do
    test "decrypt/1 recovers the original plaintext encrypt/1 produced" do
      plaintext = "super-secret-access-key"

      assert Crypto.decrypt(Crypto.encrypt(plaintext)) == plaintext
    end

    test "encrypt/1 does not produce the plaintext verbatim" do
      plaintext = "super-secret-access-key"

      refute Crypto.encrypt(plaintext) == plaintext
    end

    test "encrypt/1 is not deterministic (uses a fresh IV each time)" do
      plaintext = "super-secret-access-key"

      refute Crypto.encrypt(plaintext) == Crypto.encrypt(plaintext)
    end

    test "decrypt/1 raises if the ciphertext has been tampered with (authenticated encryption)" do
      encrypted = Crypto.encrypt("super-secret-access-key")
      start = :binary.part(encrypted, 0, byte_size(encrypted) - 1)
      tampered = start <> <<Bitwise.bxor(:binary.last(encrypted), 1)>>

      assert_raise RuntimeError, ~r/authentication failed/, fn ->
        Crypto.decrypt(tampered)
      end
    end
  end
end
