defmodule ExJagaimoBlog.Images.StsTest do
  use ExJagaimoBlog.DataCase, async: true

  alias ExJagaimoBlog.Images.Sts

  describe "scoped_policy/2" do
    test "restricts s3:PutObject to exactly the given bucket/key" do
      policy = Sts.scoped_policy("my-bucket", "uploads/1/2/favicon/abc")

      assert policy["Version"] == "2012-10-17"
      assert [statement] = policy["Statement"]
      assert statement["Effect"] == "Allow"
      assert statement["Action"] == ["s3:PutObject"]
      assert statement["Resource"] == "arn:aws:s3:::my-bucket/uploads/1/2/favicon/abc"
    end
  end

  describe "scoped_policy/3" do
    test "restricts to the given actions instead of the s3:PutObject default" do
      policy = Sts.scoped_policy("my-bucket", "uploads/1/2/favicon/abc", ["s3:DeleteObject"])

      assert [statement] = policy["Statement"]
      assert statement["Action"] == ["s3:DeleteObject"]
    end
  end

  describe "session_name/2" do
    test "is short and matches STS's allowed RoleSessionName charset" do
      name = Sts.session_name(42, "uploads/1/42/favicon/abc")

      assert String.length(name) <= 64
      assert name =~ ~r/^[\w+=,.@-]{2,64}$/
      assert name =~ "blog-42-"
    end

    test "is deterministic for the same blog_id/key" do
      assert Sts.session_name(1, "a") == Sts.session_name(1, "a")
    end
  end

  describe "operation_for/3" do
    test "instance_profile blogs get a scoped AssumeRole operation with no config overrides" do
      blog = insert(:blog, s3_auth_mode: "instance_profile", s3_bucket_name: "my-bucket")
      role_arn = "arn:aws:iam::123456789012:role/uploads"

      {operation, config_overrides} = Sts.operation_for(blog, "uploads/1/2/favicon/abc", role_arn)

      assert operation.action == :assume_role
      assert operation.params["RoleArn"] == role_arn
      assert operation.params["Policy"] =~ "my-bucket/uploads/1/2/favicon/abc"
      assert config_overrides == []
    end

    test "explicit_keys blogs get a GetSessionToken operation using the blog's own keys" do
      blog =
        insert(:blog,
          s3_auth_mode: "explicit_keys",
          s3_access_key_id: "AKIAEXPLICIT",
          s3_secret_access_key: "shh",
          s3_region: "ap-northeast-1"
        )

      {operation, config_overrides} = Sts.operation_for(blog, "uploads/1/2/favicon/abc", "unused")

      assert operation.action == :get_session_token
      assert config_overrides[:access_key_id] == "AKIAEXPLICIT"
      assert config_overrides[:secret_access_key] == "shh"
      assert config_overrides[:region] == "ap-northeast-1"
    end
  end

  describe "credentials_for/3" do
    test "returns formatted credentials on success" do
      blog = insert(:blog, s3_auth_mode: "instance_profile", s3_bucket_name: "my-bucket")

      fake_request = fn _operation, _config_overrides ->
        {:ok,
         %{
           body: %{
             access_key_id: "ASIAFAKE",
             secret_access_key: "fakesecret",
             session_token: "faketoken",
             expiration: "2026-01-01T00:00:00Z"
           }
         }}
      end

      assert {:ok, creds} = Sts.credentials_for(blog, "uploads/1/2/favicon/abc", fake_request)
      assert creds.access_key_id == "ASIAFAKE"
      assert creds.secret_access_key == "fakesecret"
      assert creds.session_token == "faketoken"
      assert creds.expiration == "2026-01-01T00:00:00Z"
      assert creds.bucket == "my-bucket"
      assert creds.key == "uploads/1/2/favicon/abc"
    end

    test "passes through an error from the request" do
      blog = insert(:blog, s3_auth_mode: "instance_profile", s3_bucket_name: "my-bucket")

      fake_request = fn _operation, _config_overrides ->
        {:error, {:http_error, 403, "denied"}}
      end

      assert {:error, {:http_error, 403, "denied"}} =
               Sts.credentials_for(blog, "uploads/1/2/favicon/abc", fake_request)
    end
  end

  describe "presigned_upload_url/3" do
    test "returns a PUT url scoped to the bucket and key, signed with the vended credentials" do
      blog =
        insert(:blog,
          s3_auth_mode: "instance_profile",
          s3_bucket_name: "my-bucket",
          s3_region: "ap-northeast-1"
        )

      fake_request = fn _operation, _config_overrides ->
        {:ok,
         %{
           body: %{
             access_key_id: "ASIAFAKE",
             secret_access_key: "fakesecret",
             session_token: "faketoken",
             expiration: "2026-01-01T00:00:00Z"
           }
         }}
      end

      assert {:ok, result} =
               Sts.presigned_upload_url(blog, "uploads/1/2/favicon/abc", fake_request)

      assert result.bucket == "my-bucket"
      assert result.key == "uploads/1/2/favicon/abc"
      assert result.upload_url =~ "my-bucket"
      assert result.upload_url =~ "uploads/1/2/favicon/abc"
      assert result.upload_url =~ "X-Amz-Security-Token"
      assert result.upload_url =~ "X-Amz-Credential=ASIAFAKE"
    end

    test "passes through an error from the request" do
      blog = insert(:blog, s3_auth_mode: "instance_profile", s3_bucket_name: "my-bucket")

      fake_request = fn _operation, _config_overrides ->
        {:error, {:http_error, 403, "denied"}}
      end

      assert {:error, {:http_error, 403, "denied"}} =
               Sts.presigned_upload_url(blog, "uploads/1/2/favicon/abc", fake_request)
    end
  end

  describe "delete_object/3" do
    test "deletes using credentials scoped to s3:DeleteObject" do
      blog =
        insert(:blog,
          s3_auth_mode: "instance_profile",
          s3_bucket_name: "my-bucket",
          s3_region: "ap-northeast-1"
        )

      test_pid = self()

      fake_request = fn operation, config_overrides ->
        send(test_pid, {:request, operation, config_overrides})

        case operation do
          %{action: :assume_role} ->
            {:ok,
             %{
               body: %{
                 access_key_id: "ASIAFAKE",
                 secret_access_key: "fakesecret",
                 session_token: "faketoken",
                 expiration: "2026-01-01T00:00:00Z"
               }
             }}

          _delete_object ->
            {:ok, %{body: ""}}
        end
      end

      assert {:ok, _result} = Sts.delete_object(blog, "uploads/1/2/favicon/abc", fake_request)

      assert_received {:request, %{action: :assume_role} = assume_op, []}
      assert assume_op.params["Policy"] =~ "s3:DeleteObject"
    end

    test "passes through an error from assuming the scoped role" do
      blog = insert(:blog, s3_auth_mode: "instance_profile", s3_bucket_name: "my-bucket")

      failing_request = fn
        %{action: :assume_role}, _config_overrides -> {:error, {:http_error, 403, "denied"}}
      end

      assert {:error, {:http_error, 403, "denied"}} =
               Sts.delete_object(blog, "uploads/1/2/favicon/abc", failing_request)
    end
  end

  describe "get_object/3" do
    test "fetches using credentials scoped to s3:GetObject" do
      blog =
        insert(:blog,
          s3_auth_mode: "instance_profile",
          s3_bucket_name: "my-bucket",
          s3_region: "ap-northeast-1"
        )

      test_pid = self()

      fake_request = fn operation, config_overrides ->
        send(test_pid, {:request, operation, config_overrides})

        case operation do
          %{action: :assume_role} ->
            {:ok,
             %{
               body: %{
                 access_key_id: "ASIAFAKE",
                 secret_access_key: "fakesecret",
                 session_token: "faketoken",
                 expiration: "2026-01-01T00:00:00Z"
               }
             }}

          _get_object ->
            {:ok, %{body: "fake-png-bytes"}}
        end
      end

      assert {:ok, %{body: "fake-png-bytes"}} =
               Sts.get_object(blog, "uploads/1/2/favicon/abc", fake_request)

      assert_received {:request, %{action: :assume_role} = assume_op, []}
      assert assume_op.params["Policy"] =~ "s3:GetObject"
    end

    test "passes through an error from assuming the scoped role" do
      blog = insert(:blog, s3_auth_mode: "instance_profile", s3_bucket_name: "my-bucket")

      failing_request = fn
        %{action: :assume_role}, _config_overrides -> {:error, {:http_error, 403, "denied"}}
      end

      assert {:error, {:http_error, 403, "denied"}} =
               Sts.get_object(blog, "uploads/1/2/favicon/abc", failing_request)
    end
  end

  describe "put_object/4" do
    test "uploads using credentials scoped to s3:PutObject" do
      blog =
        insert(:blog,
          s3_auth_mode: "instance_profile",
          s3_bucket_name: "my-bucket",
          s3_region: "ap-northeast-1"
        )

      test_pid = self()

      fake_request = fn operation, config_overrides ->
        send(test_pid, {:request, operation, config_overrides})

        case operation do
          %{action: :assume_role} ->
            {:ok,
             %{
               body: %{
                 access_key_id: "ASIAFAKE",
                 secret_access_key: "fakesecret",
                 session_token: "faketoken",
                 expiration: "2026-01-01T00:00:00Z"
               }
             }}

          _put_object ->
            {:ok, %{body: ""}}
        end
      end

      assert {:ok, _result} =
               Sts.put_object(blog, "uploads/1/2/favicon/abc-32.png", "png-bytes", fake_request)

      assert_received {:request, %{action: :assume_role} = assume_op, []}
      assert assume_op.params["Policy"] =~ "s3:PutObject"
    end

    test "passes through an error from assuming the scoped role" do
      blog = insert(:blog, s3_auth_mode: "instance_profile", s3_bucket_name: "my-bucket")

      failing_request = fn
        %{action: :assume_role}, _config_overrides -> {:error, {:http_error, 403, "denied"}}
      end

      assert {:error, {:http_error, 403, "denied"}} =
               Sts.put_object(
                 blog,
                 "uploads/1/2/favicon/abc-32.png",
                 "png-bytes",
                 failing_request
               )
    end
  end
end
