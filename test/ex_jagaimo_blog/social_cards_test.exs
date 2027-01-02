defmodule ExJagaimoBlog.SocialCardsTest do
  use ExUnit.Case, async: true

  alias ExJagaimoBlog.Blogs.Post
  alias ExJagaimoBlog.SocialCards

  describe "generate_summary/1" do
    test "strips HTML tags and collapses whitespace" do
      post = %Post{story: "<p>Hello   <strong>world</strong>.\n\nSecond   line.</p>"}

      assert SocialCards.generate_summary(post) == "Hello world. Second line."
    end

    test "truncates long stories at a word boundary with an ellipsis" do
      story = "<p>" <> String.duplicate("word ", 50) <> "</p>"
      post = %Post{story: story}

      summary = SocialCards.generate_summary(post)

      assert String.length(summary) <= 161
      assert String.ends_with?(summary, "…")
      refute summary =~ "wor…"
    end

    test "returns nil for a blank story" do
      assert SocialCards.generate_summary(%Post{story: nil}) == nil
      assert SocialCards.generate_summary(%Post{story: ""}) == nil
    end

    test "returns nil for a story that is only whitespace/markup with no text" do
      assert SocialCards.generate_summary(%Post{story: "<p>   </p>"}) == nil
    end
  end

  describe "description_for/1" do
    defp with_generated(attrs) do
      post = struct!(%Post{title: "Title", story: "<p>Story text.</p>"}, attrs)

      %{
        post
        | generated_summary: "An AI summary.",
          generated_summary_digest: SocialCards.content_digest(post)
      }
    end

    test "prefers a manual summary, then a generated one, then the story's text" do
      assert SocialCards.description_for(with_generated(summary: "Mine")) == "Mine"
      assert SocialCards.description_for(with_generated(summary: "")) == "An AI summary."
      assert SocialCards.description_for(%Post{story: "<p>Story text.</p>"}) == "Story text."
    end

    test "ignores a generated summary once the post has changed" do
      post = %{with_generated([]) | story: "<p>Rewritten.</p>"}
      assert SocialCards.description_for(post) == "Rewritten."
    end
  end

  describe "fit_sentences/1" do
    test "keeps the complete sentences that fit, in any punctuation" do
      assert SocialCards.fit_sentences("One. Two! " <> String.duplicate("x", 160)) == "One. Two!"

      assert SocialCards.fit_sentences("じゃがいもの話です。" <> String.duplicate("あ", 160)) ==
               "じゃがいもの話です。"
    end

    test "leaves text that fits alone, and returns nil when no sentence does" do
      assert SocialCards.fit_sentences("No full stop") == "No full stop"
      assert SocialCards.fit_sentences("Costs 3.5 " <> String.duplicate("x", 160)) == nil
    end
  end

  describe "pick_representative_image_url/1" do
    test "returns the first img's src" do
      story =
        ~s(<p>Text</p><img src="https://cdn.example.com/a.jpg"><img src="https://cdn.example.com/b.jpg">)

      post = %Post{story: story}

      assert SocialCards.pick_representative_image_url(post) == "https://cdn.example.com/a.jpg"
    end

    test "skips an img with a blank src and uses the next one" do
      story = ~s(<img src=""><img src="https://cdn.example.com/b.jpg">)
      post = %Post{story: story}

      assert SocialCards.pick_representative_image_url(post) == "https://cdn.example.com/b.jpg"
    end

    test "returns nil when there's no img in the story" do
      post = %Post{story: "<p>Just text, no image.</p>"}

      assert SocialCards.pick_representative_image_url(post) == nil
    end

    test "returns nil for a blank story" do
      assert SocialCards.pick_representative_image_url(%Post{story: nil}) == nil
      assert SocialCards.pick_representative_image_url(%Post{story: ""}) == nil
    end
  end
end
