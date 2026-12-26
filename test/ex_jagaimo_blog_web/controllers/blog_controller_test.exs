defmodule ExJagaimoBlogWeb.BlogControllerTest do
  use ExJagaimoBlogWeb.ConnCase

  @valid_attrs %{name: "A blog", host: "example.com"}
  @invalid_attrs %{name: nil}

  defp as_admin(conn), do: init_test_session(conn, %{current_user: "admin"})

  describe "without an admin session" do
    test "index is forbidden", %{conn: conn} do
      conn = get(conn, Routes.blog_path(conn, :index))
      assert conn.status == 403
    end

    test "show is forbidden", %{conn: conn} do
      blog = insert(:blog)
      conn = get(conn, Routes.blog_path(conn, :show, blog))
      assert conn.status == 403
    end

    test "new is forbidden", %{conn: conn} do
      conn = get(conn, Routes.blog_path(conn, :new))
      assert conn.status == 403
    end

    test "create is forbidden", %{conn: conn} do
      conn = post(conn, Routes.blog_path(conn, :create), blog: @valid_attrs)
      assert conn.status == 403
    end

    test "edit is forbidden", %{conn: conn} do
      blog = insert(:blog)
      conn = get(conn, Routes.blog_path(conn, :edit, blog))
      assert conn.status == 403
    end

    test "update is forbidden", %{conn: conn} do
      blog = insert(:blog)
      conn = put(conn, Routes.blog_path(conn, :update, blog), blog: @valid_attrs)
      assert conn.status == 403
    end

    test "delete is forbidden", %{conn: conn} do
      blog = insert(:blog)
      conn = delete(conn, Routes.blog_path(conn, :delete, blog))
      assert conn.status == 403
    end
  end

  describe "with a non-admin current_user session" do
    test "index is forbidden", %{conn: conn} do
      conn =
        conn
        |> init_test_session(%{current_user: "someone"})
        |> get(Routes.blog_path(conn, :index))

      assert conn.status == 403
    end
  end

  describe "index" do
    test "lists all blogs", %{conn: conn} do
      conn = conn |> as_admin() |> get(Routes.blog_path(conn, :index))
      assert html_response(conn, 200) =~ "Listing Blogs"
    end
  end

  describe "new blog" do
    test "renders form", %{conn: conn} do
      conn = conn |> as_admin() |> get(Routes.blog_path(conn, :new))
      assert html_response(conn, 200) =~ "New Blog"
    end
  end

  describe "create blog" do
    test "redirects to show when data is valid", %{conn: conn} do
      conn = conn |> as_admin()
      conn = post(conn, Routes.blog_path(conn, :create), blog: @valid_attrs)

      assert %{id: id} = redirected_params(conn)
      assert redirected_to(conn) == Routes.blog_path(conn, :show, id)

      conn = build_conn() |> as_admin() |> get(Routes.blog_path(conn, :show, id))
      assert html_response(conn, 200) =~ "Show Blog"
    end

    test "renders errors when data is invalid", %{conn: conn} do
      conn = conn |> as_admin() |> post(Routes.blog_path(conn, :create), blog: @invalid_attrs)
      assert html_response(conn, 200) =~ "New Blog"
    end
  end

  describe "edit blog" do
    setup [:create_blog]

    test "renders form for editing chosen blog", %{conn: conn, blog: blog} do
      conn = conn |> as_admin() |> get(Routes.blog_path(conn, :edit, blog))
      assert html_response(conn, 200) =~ "Edit Blog"
    end
  end

  describe "update blog" do
    setup [:create_blog]

    test "redirects when data is valid", %{conn: conn, blog: blog} do
      conn = conn |> as_admin()
      conn = put(conn, Routes.blog_path(conn, :update, blog), blog: @valid_attrs)
      assert redirected_to(conn) == Routes.blog_path(conn, :show, blog)

      conn = build_conn() |> as_admin() |> get(Routes.blog_path(conn, :show, blog))
      assert html_response(conn, 200)
    end

    test "renders errors when data is invalid", %{conn: conn, blog: blog} do
      conn =
        conn |> as_admin() |> put(Routes.blog_path(conn, :update, blog), blog: @invalid_attrs)

      assert html_response(conn, 200) =~ "Edit Blog"
    end
  end

  describe "delete blog" do
    setup [:create_blog]

    test "deletes chosen blog", %{conn: conn, blog: blog} do
      conn = conn |> as_admin()
      conn = delete(conn, Routes.blog_path(conn, :delete, blog))
      assert redirected_to(conn) == Routes.blog_path(conn, :index)

      assert_error_sent 404, fn ->
        build_conn() |> as_admin() |> get(Routes.blog_path(conn, :show, blog))
      end
    end
  end

  defp create_blog(_) do
    blog = insert(:blog)
    %{blog: blog}
  end
end
