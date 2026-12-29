defmodule ExJagaimoBlog.Crypto do
  @moduledoc """
  Authenticated at-rest encryption for sensitive database fields (e.g. a
  per-blog S3 secret access key), using AES-256-GCM via Erlang's `:crypto`
  directly rather than the `cloak`/`cloak_ecto` libraries -- both have an
  unpatched advisory as of this writing (cloak's AES-CTR mode lacks
  ciphertext authentication at all, allowing bit-flipping forgery), which
  defeats the point for a credential like this.

  Ciphertext layout: `iv (12 bytes) <> tag (16 bytes) <> ciphertext`.
  """

  @aad ""

  def encrypt(plaintext) when is_binary(plaintext) do
    iv = :crypto.strong_rand_bytes(12)

    {ciphertext, tag} =
      :crypto.crypto_one_time_aead(:aes_256_gcm, key(), iv, plaintext, @aad, true)

    iv <> tag <> ciphertext
  end

  def decrypt(<<iv::binary-12, tag::binary-16, ciphertext::binary>>) do
    case :crypto.crypto_one_time_aead(:aes_256_gcm, key(), iv, ciphertext, @aad, tag, false) do
      :error -> raise "ExJagaimoBlog.Crypto.decrypt/1: ciphertext authentication failed"
      plaintext -> plaintext
    end
  end

  defp key do
    :ex_jagaimo_blog
    |> Application.fetch_env!(__MODULE__)
    |> Keyword.fetch!(:key)
    |> Base.decode64!()
  end
end
