defmodule ExJagaimoBlogWeb.BlogControllerTest do
  use ExJagaimoBlogWeb.ConnCase

  @valid_attrs %{name: "A blog", host: "example.com"}
  @invalid_attrs %{name: nil}

  defp as_admin(conn) do
    log_in_user(conn, insert(:user, is_admin: true))
  end

  describe "a logged-in user who isn't an author or admin" do
    setup %{conn: conn} do
      someone_elses = insert(:blog)
      insert(:authorship, user: insert(:user), blog: someone_elses)
      %{conn: log_in_user(conn, insert(:user)), blog: someone_elses}
    end

    test "can't see, change, create or delete blogs", %{conn: conn, blog: blog} do
      assert conn |> get(~p"/blogs/#{blog}") |> response(403)
      assert conn |> get(~p"/blogs/#{blog}/edit") |> response(403)
      assert conn |> put(~p"/blogs/#{blog}", blog: %{name: "Changed"}) |> response(403)
      assert conn |> delete(~p"/blogs/#{blog}") |> response(403)
      assert conn |> get(~p"/blogs/new") |> response(403)
      assert conn |> post(~p"/blogs", blog: @valid_attrs) |> response(403)

      assert [%{name: name}] = ExJagaimoBlog.Blogs.list_blogs()
      assert name == blog.name
    end

    test "sees none of them listed or linked", %{conn: conn, blog: blog} do
      html = conn |> get(~p"/blogs") |> html_response(200)
      refute html =~ blog.host
      refute html =~ ~s(href="/blogs/new")

      html = %{conn | host: blog.host} |> get("/") |> html_response(200)
      refute html =~ "/blogs/#{blog.id}/edit"
    end
  end

  describe "an author" do
    setup %{conn: conn} do
      user = insert(:user)
      blog = insert(:blog)
      insert(:authorship, user: user, blog: blog)
      %{conn: log_in_user(conn, user), blog: blog, other: insert(:blog)}
    end

    test "can see and change their own blog, but no other", ctx do
      html = ctx.conn |> get(~p"/blogs") |> html_response(200)
      assert html =~ ctx.blog.host
      refute html =~ ctx.other.host

      assert ctx.conn |> get(~p"/blogs/#{ctx.blog}") |> html_response(200)
      assert ctx.conn |> put(~p"/blogs/#{ctx.blog}", blog: %{name: "Renamed"}) |> redirected_to()
      assert ExJagaimoBlog.Blogs.get_blog!(ctx.blog.id).name == "Renamed"

      assert ctx.conn |> put(~p"/blogs/#{ctx.other}", blog: %{name: "Renamed"}) |> response(403)
    end

    test "can't create or delete blogs, which is for admins", ctx do
      html = ctx.conn |> get(~p"/blogs") |> html_response(200)
      refute html =~ "Delete"
      refute html =~ "New Blog"

      assert ctx.conn |> delete(~p"/blogs/#{ctx.blog}") |> response(403)
      assert ctx.conn |> post(~p"/blogs", blog: @valid_attrs) |> response(403)
      assert ExJagaimoBlog.Blogs.get_blog!(ctx.blog.id)
    end
  end

  describe "without a logged-in user" do
    test "index redirects to log in", %{conn: conn} do
      conn = get(conn, ~p"/blogs")
      assert redirected_to(conn) == ~p"/users/log-in"
    end

    test "show redirects to log in", %{conn: conn} do
      blog = insert(:blog)
      conn = get(conn, ~p"/blogs/#{blog}")
      assert redirected_to(conn) == ~p"/users/log-in"
    end

    test "new redirects to log in", %{conn: conn} do
      conn = get(conn, ~p"/blogs/new")
      assert redirected_to(conn) == ~p"/users/log-in"
    end

    test "create redirects to log in", %{conn: conn} do
      conn = post(conn, ~p"/blogs", blog: @valid_attrs)
      assert redirected_to(conn) == ~p"/users/log-in"
    end

    test "edit redirects to log in", %{conn: conn} do
      blog = insert(:blog)
      conn = get(conn, ~p"/blogs/#{blog}/edit")
      assert redirected_to(conn) == ~p"/users/log-in"
    end

    test "update redirects to log in", %{conn: conn} do
      blog = insert(:blog)
      conn = put(conn, ~p"/blogs/#{blog}", blog: @valid_attrs)
      assert redirected_to(conn) == ~p"/users/log-in"
    end

    test "delete redirects to log in", %{conn: conn} do
      blog = insert(:blog)
      conn = delete(conn, ~p"/blogs/#{blog}")
      assert redirected_to(conn) == ~p"/users/log-in"
    end
  end

  describe "index" do
    test "lists all blogs", %{conn: conn} do
      conn = conn |> as_admin() |> get(~p"/blogs")
      assert html_response(conn, 200) =~ "Blogs"
    end

    test "sets a page title", %{conn: conn} do
      conn = conn |> as_admin() |> get(~p"/blogs")
      assert html_response(conn, 200) =~ "<title>Blogs</title>"
    end
  end

  describe "new blog" do
    test "renders form", %{conn: conn} do
      conn = conn |> as_admin() |> get(~p"/blogs/new")
      assert html_response(conn, 200) =~ "New blog"
    end

    test "sets a page title", %{conn: conn} do
      conn = conn |> as_admin() |> get(~p"/blogs/new")
      assert html_response(conn, 200) =~ "<title>New blog</title>"
    end
  end

  describe "create blog" do
    test "redirects to show when data is valid", %{conn: conn} do
      conn = conn |> as_admin()
      conn = post(conn, ~p"/blogs", blog: @valid_attrs)

      assert %{id: id} = redirected_params(conn)
      assert redirected_to(conn) == ~p"/blogs/#{id}"

      conn = build_conn() |> as_admin() |> get(~p"/blogs/#{id}")
      assert html_response(conn, 200) =~ @valid_attrs.name
    end

    test "renders errors when data is invalid", %{conn: conn} do
      conn = conn |> as_admin() |> post(~p"/blogs", blog: @invalid_attrs)
      assert html_response(conn, 200) =~ "New blog"
    end

    test "persists the new privacy/legal fields", %{conn: conn} do
      attrs =
        Map.merge(@valid_attrs, %{
          company_name: "Example Press K.K.",
          company_address: "1-1 Example, Shibuya-ku, Tokyo",
          privacy_contact_email: "privacy@example.com",
          jurisdiction: "Japan"
        })

      conn = conn |> as_admin() |> post(~p"/blogs", blog: attrs)
      assert %{id: id} = redirected_params(conn)

      blog = ExJagaimoBlog.Blogs.get_blog!(id)
      assert blog.company_name == "Example Press K.K."
      assert blog.company_address == "1-1 Example, Shibuya-ku, Tokyo"
      assert blog.privacy_contact_email == "privacy@example.com"
      assert blog.jurisdiction == "Japan"
    end

    test "persists cookie_consent_enabled", %{conn: conn} do
      attrs =
        Map.merge(@valid_attrs, %{
          cookie_consent_enabled: true,
          company_address: "1-1 Example, Shibuya-ku, Tokyo",
          privacy_contact_email: "privacy@example.com",
          jurisdiction: "Japan"
        })

      conn = conn |> as_admin() |> post(~p"/blogs", blog: attrs)
      assert %{id: id} = redirected_params(conn)

      assert ExJagaimoBlog.Blogs.get_blog!(id).cookie_consent_enabled == true
    end

    test "rejects enabling cookie consent without the required contact fields", %{conn: conn} do
      attrs = Map.merge(@valid_attrs, %{cookie_consent_enabled: true})

      conn = conn |> as_admin() |> post(~p"/blogs", blog: attrs)
      assert html_response(conn, 200) =~ "New blog"
    end

    test "flags the erroring tab with a warning icon, and no other tab", %{conn: conn} do
      conn = conn |> as_admin() |> post(~p"/blogs", blog: @invalid_attrs)
      document = conn |> html_response(200) |> Floki.parse_document!()

      tab_labels = Floki.find(document, "label.tab")

      basic_settings_tab = Enum.find(tab_labels, &(Floki.text(&1) =~ "Basic Settings"))
      analytics_tab = Enum.find(tab_labels, &(Floki.text(&1) =~ "Analytics"))

      assert basic_settings_tab
      assert analytics_tab

      assert Floki.find([basic_settings_tab], ".hero-exclamation-triangle") != []
      assert Floki.find([analytics_tab], ".hero-exclamation-triangle") == []
    end
  end

  describe "edit blog" do
    setup [:create_blog]

    test "renders form for editing chosen blog", %{conn: conn, blog: blog} do
      conn = conn |> as_admin() |> get(~p"/blogs/#{blog}/edit")
      assert html_response(conn, 200) =~ "Edit blog"
    end

    test "sets a page title naming the blog", %{conn: conn, blog: blog} do
      conn = conn |> as_admin() |> get(~p"/blogs/#{blog}/edit")
      assert html_response(conn, 200) =~ "<title>Edit blog: #{blog.name}</title>"
    end

    test "the Save button is actually associated with the blog form", %{conn: conn, blog: blog} do
      conn = conn |> as_admin() |> get(~p"/blogs/#{blog}/edit")
      html = html_response(conn, 200)
      document = Floki.parse_document!(html)

      [form_id] = Floki.attribute(document, ~s(form[action="/blogs/#{blog.id}"]), "id")
      assert form_id != nil and form_id != ""

      save_button = Floki.find(document, "button") |> Enum.find(&(Floki.text(&1) =~ "Save"))
      assert save_button

      assert Floki.attribute([save_button], "form") == [form_id]
    end

    test "mounts a TipTap editor on the Description field", %{conn: conn, blog: blog} do
      conn = conn |> as_admin() |> get(~p"/blogs/#{blog}/edit")
      document = conn |> html_response(200) |> Floki.parse_document!()

      [hidden] = Floki.find(document, ~s(input#blog_description[type="hidden"]))
      assert Floki.attribute([hidden], "name") == ["blog[description]"]

      mount_points = Floki.find(document, "[data-tiptap-editor]")

      assert Enum.any?(
               mount_points,
               &(Floki.attribute(&1, "data-tiptap-target") == ["#blog_description"])
             )

      assert Floki.find(document, ~s(script[src="/js/blog_editor.js"])) != []
    end
  end

  describe "update blog" do
    setup [:create_blog]

    test "stays in edit mode and flashes a confirmation when data is valid", %{
      conn: conn,
      blog: blog
    } do
      conn = conn |> as_admin()
      conn = put(conn, ~p"/blogs/#{blog}", blog: @valid_attrs)

      assert redirected_to(conn) == ~p"/blogs/#{blog}/edit"
      assert Phoenix.Flash.get(conn.assigns.flash, :info) == "Blog updated successfully."

      conn = conn |> recycle() |> get(~p"/blogs/#{blog}/edit")
      assert html_response(conn, 200) =~ "Blog updated successfully."
    end

    test "renders errors when data is invalid", %{conn: conn, blog: blog} do
      conn =
        conn |> as_admin() |> put(~p"/blogs/#{blog}", blog: @invalid_attrs)

      assert html_response(conn, 200) =~ "Edit blog"
      assert html_response(conn, 200) =~ "<title>Edit blog: #{blog.name}</title>"
    end
  end

  describe "delete blog" do
    setup [:create_blog]

    test "deletes chosen blog", %{conn: conn, blog: blog} do
      conn = conn |> as_admin()
      conn = delete(conn, ~p"/blogs/#{blog}")
      assert redirected_to(conn) == ~p"/blogs"

      assert_error_sent 404, fn ->
        build_conn() |> as_admin() |> get(~p"/blogs/#{blog}")
      end
    end
  end

  describe "readonly mode" do
    setup do
      on_exit(fn -> ExJagaimoBlog.Readonly.reset!() end)
    end

    test "rejects creating a blog while readonly mode is active", %{conn: conn} do
      conn = conn |> as_admin()
      ExJagaimoBlog.Readonly.enable()

      conn = post(conn, ~p"/blogs", blog: @valid_attrs)

      assert redirected_to(conn) == ~p"/blogs"
      refute ExJagaimoBlog.Repo.get_by(ExJagaimoBlog.Blogs.Blog, host: @valid_attrs.host)
    end

    test "rejects updating a blog while readonly mode is active", %{conn: conn} do
      blog = insert(:blog)
      conn = conn |> as_admin()
      ExJagaimoBlog.Readonly.enable()

      conn = put(conn, ~p"/blogs/#{blog}", blog: @valid_attrs)

      assert redirected_to(conn) == ~p"/blogs"
      refute ExJagaimoBlog.Repo.get!(ExJagaimoBlog.Blogs.Blog, blog.id).name == @valid_attrs.name
    end

    test "rejects deleting a blog while readonly mode is active", %{conn: conn} do
      blog = insert(:blog)
      conn = conn |> as_admin()
      ExJagaimoBlog.Readonly.enable()

      conn = delete(conn, ~p"/blogs/#{blog}")

      assert redirected_to(conn) == ~p"/blogs"
      assert ExJagaimoBlog.Repo.get(ExJagaimoBlog.Blogs.Blog, blog.id)
    end
  end

  defp create_blog(_) do
    blog = insert(:blog)
    %{blog: blog}
  end
end
