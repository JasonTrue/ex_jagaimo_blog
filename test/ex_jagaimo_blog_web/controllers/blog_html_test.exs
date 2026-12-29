defmodule ExJagaimoBlogWeb.BlogHTMLTest do
  use ExJagaimoBlog.DataCase, async: true

  alias ExJagaimoBlog.Blogs.Blog
  alias ExJagaimoBlogWeb.BlogHTML

  describe "default_settings_tab/1" do
    test "defaults to Basic Settings when there are no errors" do
      changeset = Blog.changeset(%Blog{}, %{name: "A blog"})
      assert BlogHTML.default_settings_tab(changeset) == "Basic Settings"
    end

    test "picks the tab a validation error actually belongs to" do
      changeset =
        Blog.changeset(%Blog{}, %{
          name: "A blog",
          s3_auth_mode: "explicit_keys"
        })

      refute changeset.valid?
      assert BlogHTML.default_settings_tab(changeset) == "Image Upload"
    end

    test "defaults to Basic Settings when the only error is there" do
      changeset = Blog.changeset(%Blog{}, %{name: ""})

      refute changeset.valid?
      assert BlogHTML.default_settings_tab(changeset) == "Basic Settings"
    end
  end
end
