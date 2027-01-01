defmodule ExJagaimoBlog.Images.Sts do
  @moduledoc """
  Vends short-lived, upload-scoped AWS credentials for direct-to-S3 browser
  uploads.

  `instance_profile` blogs get `sts:AssumeRole` against a purpose-built IAM
  role (`config :ex_jagaimo_blog, :images_upload_role_arn`), scoped with a
  session policy restricting `s3:PutObject` to the exact computed key --
  this app controls that role's trust policy, so it can narrow permissions
  per request.

  `explicit_keys` blogs supply an admin's own IAM user, possibly in a
  different AWS account entirely, which can't be added to that role's trust
  policy -- so they get `sts:GetSessionToken` instead, using that blog's own
  keys. The resulting credentials carry whatever permissions that IAM user's
  own policy already grants; there is no way to narrow them further. This is
  a real, documented limitation of `explicit_keys` mode, not a bug.
  """

  alias ExAws.STS
  alias ExJagaimoBlog.Blogs.Blog

  @session_duration_seconds 900

  @doc "The session policy scoping `actions` (default `s3:PutObject`) to exactly `bucket/key`."
  def scoped_policy(bucket, key, actions \\ ["s3:PutObject"]) do
    %{
      "Version" => "2012-10-17",
      "Statement" => [
        %{
          "Effect" => "Allow",
          "Action" => actions,
          "Resource" => "arn:aws:s3:::#{bucket}/#{key}"
        }
      ]
    }
  end

  @doc """
  A RoleSessionName -- STS requires `[\\w+=,.@-]{2,64}`, so this hashes the
  key rather than embedding it directly.
  """
  def session_name(blog_id, key) do
    digest = :crypto.hash(:sha256, key) |> Base.encode16(case: :lower) |> binary_part(0, 16)
    "blog-#{blog_id}-#{digest}"
  end

  @doc """
  Builds the `ExAws.Operation.Query` for this blog's auth mode, plus any
  per-request config overrides `ExAws.request/2` needs to apply. `actions`
  (default `s3:PutObject`) is only meaningful for `instance_profile` blogs
  -- `explicit_keys`' `GetSessionToken` can't carry a session policy, so
  its credentials are scoped only by whatever that IAM user's own policy
  already grants (see the moduledoc).
  """
  def operation_for(blog, key, role_arn, actions \\ ["s3:PutObject"])

  def operation_for(%Blog{s3_auth_mode: "instance_profile"} = blog, key, role_arn, actions) do
    operation =
      STS.assume_role(role_arn, session_name(blog.id, key),
        duration: @session_duration_seconds,
        policy: scoped_policy(blog.s3_bucket_name, key, actions)
      )

    {operation, []}
  end

  def operation_for(%Blog{s3_auth_mode: "explicit_keys"} = blog, _key, _role_arn, _actions) do
    operation = STS.get_session_token(duration: @session_duration_seconds)

    config_overrides = [
      access_key_id: blog.s3_access_key_id,
      secret_access_key: blog.s3_secret_access_key,
      region: blog.s3_region
    ]

    {operation, config_overrides}
  end

  @doc """
  Requests scoped credentials, for `actions` (default `s3:PutObject`), for
  an operation on `key` on `blog`'s bucket. `request_fn` defaults to
  `ExAws.request/2` and exists so callers (notably tests) can inject a fake
  responder instead of making a real AWS call.
  """
  def credentials_for(blog, key, request_fn \\ &ExAws.request/2, actions \\ ["s3:PutObject"])

  def credentials_for(%Blog{} = blog, key, request_fn, actions) do
    {operation, config_overrides} = operation_for(blog, key, role_arn!(), actions)

    operation
    |> request_fn.(config_overrides)
    |> format_response(blog, key)
  end

  defp format_response({:ok, %{body: body}}, blog, key) do
    {:ok,
     %{
       access_key_id: body.access_key_id,
       secret_access_key: body.secret_access_key,
       session_token: body.session_token,
       expiration: body.expiration,
       bucket: blog.s3_bucket_name,
       region: blog.s3_region,
       key: key
     }}
  end

  defp format_response({:error, reason}, _blog, _key), do: {:error, reason}

  @doc """
  Vends a short-lived, scoped `PUT` url the browser can upload directly to,
  signed locally with the credentials from `credentials_for/3` -- no
  further AWS call. The vended STS credentials (not a long-lived secret)
  never leave this function; only the already-signed url is returned.
  """
  def presigned_upload_url(%Blog{} = blog, key, request_fn \\ &ExAws.request/2) do
    with {:ok, creds} <- credentials_for(blog, key, request_fn) do
      config =
        ExAws.Config.new(:s3,
          access_key_id: creds.access_key_id,
          secret_access_key: creds.secret_access_key,
          security_token: creds.session_token,
          region: creds.region
        )

      case ExAws.S3.presigned_url(config, :put, creds.bucket, creds.key,
             expires_in: @session_duration_seconds
           ) do
        {:ok, url} -> {:ok, Map.put(creds, :upload_url, url)}
        {:error, reason} -> {:error, reason}
      end
    end
  end

  @doc """
  Deletes the S3 object at `key` on `blog`'s bucket, using credentials
  scoped to exactly `s3:DeleteObject` on that key -- a server-side AWS
  call (unlike `presigned_upload_url/3`, there's no browser step for
  deletion).
  """
  def delete_object(%Blog{} = blog, key, request_fn \\ &ExAws.request/2) do
    with {:ok, creds} <- credentials_for(blog, key, request_fn, ["s3:DeleteObject"]) do
      creds.bucket
      |> ExAws.S3.delete_object(creds.key)
      |> request_fn.(config_overrides_for(creds))
    end
  end

  @doc """
  Fetches the S3 object at `key` on `blog`'s bucket, using credentials
  scoped to exactly `s3:GetObject` on that key -- used by
  `ExJagaimoBlog.Images.FaviconVariantsWorker` to download the original
  upload before resizing it.
  """
  def get_object(%Blog{} = blog, key, request_fn \\ &ExAws.request/2) do
    with {:ok, creds} <- credentials_for(blog, key, request_fn, ["s3:GetObject"]) do
      creds.bucket
      |> ExAws.S3.get_object(creds.key)
      |> request_fn.(config_overrides_for(creds))
    end
  end

  @doc """
  Uploads `body` to the S3 object at `key` on `blog`'s bucket, using
  credentials scoped to exactly `s3:PutObject` on that key -- used by
  `ExJagaimoBlog.Images.FaviconVariantsWorker` to store each resized
  favicon variant (unlike the original upload, this is a server-side
  AWS call, not a browser-signed `presigned_upload_url/3`).
  """
  def put_object(%Blog{} = blog, key, body, request_fn \\ &ExAws.request/2) do
    with {:ok, creds} <- credentials_for(blog, key, request_fn, ["s3:PutObject"]) do
      creds.bucket
      |> ExAws.S3.put_object(creds.key, body)
      |> request_fn.(config_overrides_for(creds))
    end
  end

  defp config_overrides_for(creds) do
    [
      access_key_id: creds.access_key_id,
      secret_access_key: creds.secret_access_key,
      security_token: creds.session_token,
      region: creds.region
    ]
  end

  defp role_arn! do
    Application.get_env(:ex_jagaimo_blog, :images_upload_role_arn) ||
      raise """
      :images_upload_role_arn is not configured (set IMAGES_UPLOAD_ROLE_ARN).
      instance_profile-mode blogs need this IAM role to vend scoped upload
      credentials via sts:AssumeRole.
      """
  end
end
