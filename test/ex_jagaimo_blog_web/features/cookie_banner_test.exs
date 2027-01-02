defmodule ExJagaimoBlogWeb.Features.CookieBannerTest do
  use ExJagaimoBlogWeb.FeatureCase, async: true

  setup %{conn: conn} do
    blog = insert(:blog, host: "post-embed-test.example.com", cookie_consent_enabled: true)
    %{conn: visit(conn, "http://#{blog.host}.localtest.me:4002/archive")}
  end

  defp assert_layout(conn, layout) do
    conn
    |> evaluate("""
      (() => {
        const banner = document.querySelector("[data-cookie-consent-banner]")
        const box = element => element.getBoundingClientRect()
        const style = getComputedStyle(banner)
        const width = banner.clientWidth -
          parseFloat(style.paddingLeft) - parseFloat(style.paddingRight)
        const text = box(banner.querySelector("p"))
        const buttons = [...banner.querySelectorAll("button")].map(box)
        const stacked = Math.abs(text.width - width) < 1 &&
          buttons.every(button => button.top >= text.bottom) &&
          Math.abs(Math.min(...buttons.map(button => button.left)) - text.left) < 1 &&
          Math.abs(Math.max(...buttons.map(button => button.right)) - text.right) < 1
        const beside = buttons.every(button => button.left >= text.right)
        document.body.dataset.layout = stacked ? "stacked" : beside ? "beside" : "neither"
      })()
    """)
    |> assert_has("body[data-layout=#{layout}]")
  end

  for width <- [320, 390, 500, 640] do
    @tag browser_context_opts: [viewport: %{width: width, height: 600}]
    test "at #{width} pixels, the message fills the width, and so do the buttons below", %{
      conn: conn
    } do
      assert_layout(conn, "stacked")
    end
  end

  @tag browser_context_opts: [viewport: %{width: 1024, height: 600}]
  test "on larger screens, the buttons are beside the message", %{conn: conn} do
    assert_layout(conn, "beside")
  end
end
