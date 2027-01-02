defmodule ExJagaimoBlog.Comments.CommentHTMLTest do
  use ExUnit.Case, async: true

  import ExJagaimoBlog.Comments.CommentHTML, only: [clean: 1]

  test "keeps simple formatting, without its attributes" do
    assert clean(~S{<p class="x" onclick="a()">Hi<br>there, <b>Jason</b></p>}) ==
             "<p>Hi<br>there, <b>Jason</b></p>"
  end

  test "keeps web links, marked as not ours" do
    assert clean(~s(<a href="https://example.com/?a=1&amp;b=2" target="_new">x</a>)) ==
             ~s(<a href="https://example.com/?a=1&amp;b=2" rel="nofollow ugc noopener">x</a>)
  end

  test "drops other links, but not their text" do
    for href <- [
          "javascript:alert",
          " JAVASCRIPT:alert",
          "java&#10;script:alert",
          "data:text/html,x",
          "//x.com",
          "mailto:a",
          "/posts"
        ] do
      assert clean(~s(<a href="#{href}">x</a>)) == "x"
    end
  end

  test "nothing else gets through" do
    for html <- [
          "<script>alert(1)</script>",
          "<SCRIPT SRC=//x.com></SCRIPT>",
          "<style>p{}</style>",
          ~S(<iframe src="https://x.com"></iframe>),
          "<!-- a comment -->",
          ~S{<img src=x onerror="alert(1)">},
          "<svg/onload=alert(1)>",
          ~S(<object data="x"></object>)
        ] do
      assert clean("a#{html}") == "a"
    end

    assert clean("<div><font color=red>a</font></div>") == "a"
  end

  test "markup that was typed as text stays text" do
    typed = "&lt;script&gt;alert(1)&lt;/script&gt;"
    assert clean(typed) == typed

    assert clean(~S{<a href='http://x.com/"onmouseover="alert(1)'>x</a>}) =~
             ~S{href="http://x.com/&quot;onmouseover=&quot;alert(1)"}
  end

  test "email addresses are hidden" do
    html =
      clean(
        ~s(<p>Write to potato.fan+a@mail.example.com. <a href="https://x.com/?q=a@b.com">a@b.com</a></p>)
      )

    refute html =~ "@"
    assert html =~ "Write to [email hidden]."
  end

  test "blank and plain text", do: assert({clean(nil), clean("a & b")} == {"", "a &amp; b"})
end
