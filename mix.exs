defmodule ExJagaimoBlog.MixProject do
  use Mix.Project

  def project do
    [
      app: :ex_jagaimo_blog,
      version: "0.1.0",
      elixir: "~> 1.7",
      elixirc_paths: elixirc_paths(Mix.env()),
      compilers: Mix.compilers(),
      start_permanent: Mix.env() == :prod,
      aliases: aliases(),
      deps: deps(),
      listeners: [Phoenix.CodeReloader]
    ]
  end

  # Configuration for the OTP application.
  #
  # Type `mix help compile.app` for more information.
  def application do
    [
      mod: {ExJagaimoBlog.Application, []},
      extra_applications: [:logger, :runtime_tools]
    ]
  end

  def cli do
    [
      preferred_envs: [precommit: :test]
    ]
  end

  # Specifies which paths to compile per environment.
  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  # Specifies your project dependencies.
  #
  # Type `mix help deps` for examples and options.
  defp deps do
    [
      {:"@tailwindcss/typography",
       github: "tailwindlabs/tailwindcss-typography",
       tag: "v0.5.19",
       app: false,
       compile: false,
       depth: 1},
      {:argon2_elixir, "~> 4.0"},
      {:bcrypt_elixir, "~> 3.0"},
      {:credo, "~> 1.7", only: :dev},
      {:daisyui,
       github: "saadeghi/daisyui",
       tag: "v5.5.20",
       sparse: "packages/bundle",
       app: false,
       compile: false,
       depth: 1},
      {:dialyxir, "~> 1.4", runtime: false},
      {:ecto_sql, "~> 3.10"},
      {:esbuild, "~> 0.10", runtime: Mix.env() == :dev},
      {:configparser_ex, "~> 5.0", only: :dev},
      {:ex_aws, "~> 2.8"},
      {:ex_aws_s3, "~> 2.6"},
      {:ex_aws_sts, "~> 2.3"},
      {:ex_machina, "~> 2.7", only: :test},
      {:faker, "~> 0.19.0", only: :test},
      {:finch, "~> 0.16"},
      {:floki, "~> 0.34"},
      {:gen_smtp, "~> 1.2"},
      {:gettext, "~> 1.1"},
      {:hackney, "~> 4.15"},
      # Pinned: 0.1.17 (the latest otherwise resolved) breaks
      # Phoenix.LiveViewTest's duplicate-id/missing-form-id checks against
      # our phoenix_live_view 1.2.18 (Enumerable not implemented for
      # LazyHTML, raised from dom.ex's detect_duplicate_ids/2) -- 0.1.12 is
      # confirmed working with phoenix_live_view 1.2.x elsewhere.
      {:lazy_html, "0.1.16", only: :test},
      {:heroicons,
       github: "tailwindlabs/heroicons",
       tag: "v2.2.0",
       sparse: "optimized",
       app: false,
       compile: false,
       depth: 1},
      # Favicon variant resizing (FaviconVariantsWorker) -- wraps Vix/libvips.
      {:image, "~> 0.54"},
      {:jason, "~> 1.4"},
      {:oban, "~> 2.24"},
      {:oban_web, "~> 2.13"},
      {:phoenix, "~> 1.7"},
      {:phoenix_ecto, "~> 4.1"},
      {:phoenix_html, "~> 4.0"},
      {:phoenix_html_helpers, "~> 1.0"},
      {:phoenix_live_dashboard, "~> 0.6"},
      {:phoenix_live_reload, "~> 1.2", only: :dev},
      {:phoenix_live_view, "~> 1.2"},
      {:phoenix_test, "~> 0.14.0", only: :test},
      {:phoenix_test_playwright, "~> 0.19.0", only: :test, runtime: false},
      {:plug_cowboy, "~> 2.0"},
      {:postgrex, ">= 0.0.0"},
      {:sweet_xml, "~> 0.7.5"},
      {:swoosh, "~> 1.17"},
      {:tailwind, "~> 0.5", runtime: Mix.env() == :dev},
      {:telemetry_metrics, "~> 1.0"},
      {:telemetry_poller, "~> 1.0"},
      {:timex, "~> 4.0"}
    ]
  end

  # Aliases are shortcuts or tasks specific to the current project.
  # For example, to install project dependencies and perform other setup tasks, run:
  #
  #     $ mix setup
  #
  # See the documentation for `Mix` for more info on aliases.
  defp aliases do
    [
      setup: ["deps.get", "ecto.setup", "assets.setup", "assets.build"],
      "ecto.setup": ["ecto.create", "ecto.migrate", "run priv/repo/seeds.exs"],
      "ecto.reset": ["ecto.drop", "ecto.setup"],
      test: ["ecto.create --quiet", "ecto.migrate --quiet", "test"],
      "assets.setup": ["esbuild.install --if-missing", "tailwind.install --if-missing"],
      "assets.build": [
        "esbuild default",
        "esbuild post_editor",
        "esbuild cookie_consent",
        "esbuild blog_editor",
        "tailwind default"
      ],
      "assets.deploy": [
        "esbuild default --minify",
        "esbuild post_editor --minify",
        "esbuild cookie_consent --minify",
        "esbuild blog_editor --minify",
        "tailwind default --minify",
        "phx.digest"
      ],
      precommit: ["compile --warnings-as-errors", "deps.unlock --unused", "format", "test"]
    ]
  end
end
