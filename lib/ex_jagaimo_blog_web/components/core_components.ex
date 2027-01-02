defmodule ExJagaimoBlogWeb.CoreComponents do
  @moduledoc """
  Provides core UI components.

  At first glance, this module may seem daunting, but its goal is to provide
  core building blocks for your application, such as tables, forms, and
  inputs. The components consist mostly of markup and are well-documented
  with doc strings and declarative assigns. You may customize and style
  them in any way you want, based on your application growth and needs.

  The foundation for styling is Tailwind CSS, a utility-first CSS framework,
  augmented with daisyUI, a Tailwind CSS plugin that provides UI components
  and themes. Here are useful references:

    * [daisyUI](https://daisyui.com/docs/intro/) - a good place to get
      started and see the available components.

    * [Tailwind CSS](https://tailwindcss.com) - the foundational framework
      we build on. You will use it for layout, sizing, flexbox, grid, and
      spacing.

    * [Heroicons](https://heroicons.com) - see `icon/1` for usage.

    * [Phoenix.Component](https://phoenix-live-view.hexdocs.pm/Phoenix.Component.html) -
      the component system used by Phoenix. Some components, such as `<.link>`
      and `<.form>`, are defined there.

  """
  use Phoenix.Component
  use Gettext, backend: ExJagaimoBlogWeb.Gettext
  use ExJagaimoBlogWeb, :verified_routes

  alias Phoenix.LiveView.JS

  @doc """
  Renders flash notices.

  ## Examples

      <.flash kind={:info} flash={@flash} />
      <.flash
        id="welcome-back"
        kind={:info}
        phx-mounted={show("#welcome-back") |> JS.remove_attribute("hidden")}
        hidden
      >
        Welcome Back!
      </.flash>
  """
  attr :id, :string, doc: "the optional id of flash container"
  attr :flash, :map, default: %{}, doc: "the map of flash messages to display"
  attr :title, :string, default: nil
  attr :kind, :atom, values: [:info, :error], doc: "used for styling and flash lookup"
  attr :rest, :global, doc: "the arbitrary HTML attributes to add to the flash container"

  slot :inner_block, doc: "the optional inner block that renders the flash message"

  def flash(assigns) do
    assigns = assign_new(assigns, :id, fn -> "flash-#{assigns.kind}" end)

    ~H"""
    <div
      :if={msg = render_slot(@inner_block) || Phoenix.Flash.get(@flash, @kind)}
      id={@id}
      phx-click={JS.push("lv:clear-flash", value: %{key: @kind}) |> hide("##{@id}")}
      role="alert"
      class="toast toast-top toast-end z-50"
      {@rest}
    >
      <div class={[
        "alert w-80 sm:w-96 max-w-80 sm:max-w-96 text-wrap",
        @kind == :info && "alert-info",
        @kind == :error && "alert-error"
      ]}>
        <.icon :if={@kind == :info} name="hero-information-circle" class="size-5 shrink-0" />
        <.icon :if={@kind == :error} name="hero-exclamation-circle" class="size-5 shrink-0" />
        <div>
          <p :if={@title} class="font-semibold">{@title}</p>
          <p>{msg}</p>
        </div>
        <div class="flex-1" />
        <button type="button" class="group self-start cursor-pointer" aria-label={gettext("close")}>
          <.icon name="hero-x-mark" class="size-5 opacity-40 group-hover:opacity-70" />
        </button>
      </div>
    </div>
    """
  end

  @doc """
  Renders the standard pair of info/error flash toasts. Used by the `:live`
  layout, since a LiveView's `@flash` isn't rendered by the root layout the
  way a controller-rendered page's is.
  """
  attr :flash, :map, required: true
  attr :id, :string, default: "flash-group"

  def flash_group(assigns) do
    ~H"""
    <div id={@id} aria-live="polite">
      <.flash kind={:info} flash={@flash} />
      <.flash kind={:error} flash={@flash} />
    </div>
    """
  end

  @doc """
  Renders a button with navigation support.

  ## Examples

      <.button>Send!</.button>
      <.button phx-click="go" variant="primary">Send!</.button>
      <.button navigate={~p"/"}>Home</.button>
  """
  attr :rest, :global, include: ~w(href navigate patch method download name value disabled form)
  attr :class, :any
  attr :variant, :string, values: ~w(primary)
  slot :inner_block, required: true

  def button(%{rest: rest} = assigns) do
    variants = %{"primary" => "btn-primary", nil => "btn-primary btn-soft"}

    assigns =
      assign_new(assigns, :class, fn ->
        ["btn", Map.fetch!(variants, assigns[:variant])]
      end)

    if rest[:href] || rest[:navigate] || rest[:patch] do
      ~H"""
      <.link class={@class} {@rest}>
        {render_slot(@inner_block)}
      </.link>
      """
    else
      ~H"""
      <button class={@class} {@rest}>
        {render_slot(@inner_block)}
      </button>
      """
    end
  end

  @doc """
  Renders an input with label and error messages.

  A `Phoenix.HTML.FormField` may be passed as argument,
  which is used to retrieve the input name, id, and values.
  Otherwise all attributes may be passed explicitly.

  ## Types

  This function accepts all HTML input types, considering that:

    * You may also set `type="select"` to render a `<select>` tag

    * `type="checkbox"` is used exclusively to render boolean values

    * For live file uploads, see `Phoenix.Component.live_file_input/1`

  See https://developer.mozilla.org/en-US/docs/Web/HTML/Element/input
  for more information. Unsupported types, such as radio, are best
  written directly in your templates.

  ## Examples

  ```heex
  <.input field={@form[:email]} type="email" />
  <.input name="my-input" errors={["oh no!"]} />
  ```

  ## Select type

  When using `type="select"`, you must pass the `options` and optionally
  a `value` to mark which option should be preselected.

  ```heex
  <.input field={@form[:user_type]} type="select" options={["Admin": "admin", "User": "user"]} />
  ```

  For more information on what kind of data can be passed to `options` see
  [`options_for_select`](https://phoenix-html.hexdocs.pm/Phoenix.HTML.Form.html#options_for_select/2).
  """
  attr :id, :any, default: nil
  attr :name, :any
  attr :label, :string, default: nil
  attr :value, :any

  attr :type, :string,
    default: "text",
    values: ~w(checkbox color date datetime-local email file month number password
               search select tel text textarea time url week hidden)

  attr :field, Phoenix.HTML.FormField,
    doc: "a form field struct retrieved from the form, for example: @form[:email]"

  attr :errors, :list, default: []
  attr :checked, :boolean, doc: "the checked flag for checkbox inputs"
  attr :prompt, :string, default: nil, doc: "the prompt for select inputs"
  attr :options, :list, doc: "the options to pass to Phoenix.HTML.Form.options_for_select/2"
  attr :multiple, :boolean, default: false, doc: "the multiple flag for select inputs"
  attr :class, :any, default: nil, doc: "the input class to use over defaults"
  attr :error_class, :any, default: nil, doc: "the input error class to use over defaults"

  attr :rest, :global,
    include: ~w(accept autocomplete capture cols disabled form list max maxlength min minlength
                multiple pattern placeholder readonly required rows size step)

  def input(%{field: %Phoenix.HTML.FormField{} = field} = assigns) do
    errors = if Phoenix.Component.used_input?(field), do: field.errors, else: []

    assigns
    |> assign(field: nil, id: assigns.id || field.id)
    |> assign(:errors, Enum.map(errors, &translate_error(&1)))
    |> assign_new(:name, fn -> if assigns.multiple, do: field.name <> "[]", else: field.name end)
    |> assign_new(:value, fn -> field.value end)
    |> input()
  end

  def input(%{type: "hidden"} = assigns) do
    ~H"""
    <input type="hidden" id={@id} name={@name} value={@value} {@rest} />
    """
  end

  def input(%{type: "checkbox"} = assigns) do
    assigns =
      assign_new(assigns, :checked, fn ->
        Phoenix.HTML.Form.normalize_value("checkbox", assigns[:value])
      end)

    ~H"""
    <div class="fieldset mb-2">
      <label for={@id}>
        <input
          type="hidden"
          name={@name}
          value="false"
          disabled={@rest[:disabled]}
          form={@rest[:form]}
        />
        <span class="label">
          <input
            type="checkbox"
            id={@id}
            name={@name}
            value="true"
            checked={@checked}
            class={@class || "checkbox checkbox-sm"}
            {@rest}
          />{@label}
        </span>
      </label>
      <.error :for={msg <- @errors}>{msg}</.error>
    </div>
    """
  end

  def input(%{type: "select"} = assigns) do
    ~H"""
    <div class="fieldset mb-2">
      <label for={@id}>
        <span :if={@label} class="label mb-1">{@label}</span>
        <select
          id={@id}
          name={@name}
          class={[@class || "w-full select", @errors != [] && (@error_class || "select-error")]}
          multiple={@multiple}
          {@rest}
        >
          <option :if={@prompt} value="">{@prompt}</option>
          {Phoenix.HTML.Form.options_for_select(@options, @value)}
        </select>
      </label>
      <.error :for={msg <- @errors}>{msg}</.error>
    </div>
    """
  end

  def input(%{type: "textarea"} = assigns) do
    ~H"""
    <div class="fieldset mb-2">
      <label for={@id}>
        <span :if={@label} class="label mb-1">{@label}</span>
        <textarea
          id={@id}
          name={@name}
          class={[
            @class || "w-full textarea",
            @errors != [] && (@error_class || "textarea-error")
          ]}
          {@rest}
        >{Phoenix.HTML.Form.normalize_value("textarea", @value)}</textarea>
      </label>
      <.error :for={msg <- @errors}>{msg}</.error>
    </div>
    """
  end

  # All other inputs text, datetime-local, url, password, etc. are handled here...
  def input(assigns) do
    ~H"""
    <div class="fieldset mb-2">
      <label for={@id}>
        <span :if={@label} class="label mb-1">{@label}</span>
        <input
          type={@type}
          name={@name}
          id={@id}
          value={Phoenix.HTML.Form.normalize_value(@type, @value)}
          class={[
            @class || "w-full input",
            @errors != [] && (@error_class || "input-error")
          ]}
          {@rest}
        />
      </label>
      <.error :for={msg <- @errors}>{msg}</.error>
    </div>
    """
  end

  # Helper used by inputs to generate form errors
  defp error(assigns) do
    ~H"""
    <p class="mt-1.5 flex gap-2 items-center text-sm text-error">
      <.icon name="hero-exclamation-circle" class="size-5" />
      {render_slot(@inner_block)}
    </p>
    """
  end

  @doc """
  Renders a header with title.
  """
  slot :inner_block, required: true
  slot :subtitle
  slot :actions

  def header(assigns) do
    ~H"""
    <header class={[@actions != [] && "flex items-center justify-between gap-6", "pb-4"]}>
      <div>
        <h1 class="text-lg font-semibold leading-8">
          {render_slot(@inner_block)}
        </h1>
        <p :if={@subtitle != []} class="text-sm text-base-content/70">
          {render_slot(@subtitle)}
        </p>
      </div>
      <div class="flex-none">{render_slot(@actions)}</div>
    </header>
    """
  end

  @doc """
  Renders a table with generic styling.

  ## Examples

      <.table id="users" rows={@users}>
        <:col :let={user} label="id">{user.id}</:col>
        <:col :let={user} label="username">{user.username}</:col>
      </.table>
  """
  attr :id, :string, required: true
  attr :rows, :list, required: true
  attr :row_id, :any, default: nil, doc: "the function for generating the row id"
  attr :row_click, :any, default: nil, doc: "the function for handling phx-click on each row"

  attr :row_item, :any,
    default: &Function.identity/1,
    doc: "the function for mapping each row before calling the :col and :action slots"

  slot :col, required: true do
    attr :label, :string
  end

  slot :action, doc: "the slot for showing user actions in the last table column"

  def table(assigns) do
    assigns =
      with %{rows: %Phoenix.LiveView.LiveStream{}} <- assigns do
        assign(assigns, row_id: assigns.row_id || fn {id, _item} -> id end)
      end

    ~H"""
    <table class="table table-zebra">
      <thead>
        <tr>
          <th :for={col <- @col}>{col[:label]}</th>
          <th :if={@action != []}>
            <span class="sr-only">{gettext("Actions")}</span>
          </th>
        </tr>
      </thead>
      <tbody id={@id} phx-update={is_struct(@rows, Phoenix.LiveView.LiveStream) && "stream"}>
        <tr :for={row <- @rows} id={@row_id && @row_id.(row)}>
          <td
            :for={col <- @col}
            phx-click={@row_click && @row_click.(row)}
            class={@row_click && "hover:cursor-pointer"}
          >
            {render_slot(col, @row_item.(row))}
          </td>
          <td :if={@action != []} class="w-0 font-semibold">
            <div class="flex gap-4">
              <%= for action <- @action do %>
                {render_slot(action, @row_item.(row))}
              <% end %>
            </div>
          </td>
        </tr>
      </tbody>
    </table>
    """
  end

  @doc """
  Renders a data list.

  ## Examples

      <.list>
        <:item title="Title">{@post.title}</:item>
        <:item title="Views">{@post.views}</:item>
      </.list>
  """
  slot :item, required: true do
    attr :title, :string, required: true
  end

  def list(assigns) do
    ~H"""
    <ul class="list">
      <li :for={item <- @item} class="list-row">
        <div class="list-col-grow">
          <div class="font-bold">{item.title}</div>
          <div>{render_slot(item)}</div>
        </div>
      </li>
    </ul>
    """
  end

  @doc """
  Renders a [Heroicon](https://heroicons.com).

  Heroicons come in three styles – outline, solid, and mini.
  By default, the outline style is used, but solid and mini may
  be applied by using the `-solid` and `-mini` suffix.

  You can customize the size and colors of the icons by setting
  width, height, and background color classes.

  Icons are extracted from the `deps/heroicons` directory and bundled within
  your compiled app.css by the plugin in `assets/vendor/heroicons.js`.

  ## Examples

      <.icon name="hero-x-mark" />
      <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
  """
  attr :name, :string, required: true
  attr :class, :any, default: "size-4"

  def icon(%{name: "hero-" <> _} = assigns) do
    ~H"""
    <span class={[@name, @class]} />
    """
  end

  @doc """
  Renders the OpenGraph/Twitter card `<meta>` tags for `@card` (an
  `ExJagaimoBlogWeb.Helpers.SocialCardHelper.Card{}`) -- renders nothing
  when `@card` is `nil`. Pinterest Rich Pins read these same OpenGraph/
  article tags, so no separate Pinterest-specific tags are needed.
  """
  attr :card, :any, default: nil

  def social_card_meta_tags(%{card: nil} = assigns) do
    ~H""
  end

  def social_card_meta_tags(assigns) do
    ~H"""
    <link rel="canonical" href={@card.url} />
    <meta property="og:type" content={@card.type} />
    <meta property="og:title" content={@card.title} />
    <meta property="og:url" content={@card.url} />
    <meta :if={@card.site_name} property="og:site_name" content={@card.site_name} />
    <meta :if={@card.description} property="og:description" content={@card.description} />
    <meta :if={@card.image_url} property="og:image" content={@card.image_url} />

    <%= if @card.type == "article" do %>
      <meta :if={@card.published_time} property="article:published_time" content={DateTime.to_iso8601(@card.published_time)} />
      <meta :if={@card.modified_time} property="article:modified_time" content={DateTime.to_iso8601(@card.modified_time)} />
      <meta :if={@card.author_url} property="article:author" content={@card.author_url} />
      <meta :for={tag_name <- @card.tag_names} property="article:tag" content={tag_name} />
    <% end %>

    <meta name="twitter:card" content={if @card.image_url, do: "summary_large_image", else: "summary"} />
    <meta name="twitter:title" content={@card.title} />
    <meta :if={@card.description} name="twitter:description" content={@card.description} />
    <meta :if={@card.image_url} name="twitter:image" content={@card.image_url} />
    <script :if={@card.type in ["article", "profile"]} type="application/ld+json">
      <%= Phoenix.HTML.raw(structured_data(@card)) %>
    </script>
    """
  end

  # escape: :html_safe keeps a "</script>" in a title from ending the element.
  defp structured_data(card) do
    card
    |> structured_page()
    |> Map.put("@context", "https://schema.org")
    |> reject_nil()
    |> Jason.encode!(escape: :html_safe)
  end

  defp structured_page(%{type: "profile"} = card) do
    %{
      "@type" => "ProfilePage",
      "url" => card.url,
      "mainEntity" =>
        card.title
        |> structured_person(card.url, card.author_links)
        |> Map.merge(%{"description" => card.description, "image" => card.image_url})
        |> reject_nil()
    }
  end

  defp structured_page(card) do
    %{
      "@type" => "BlogPosting",
      "headline" => card.title,
      "description" => card.description,
      "image" => card.image_url,
      "url" => card.url,
      "mainEntityOfPage" => card.url,
      "datePublished" => card.published_time,
      "dateModified" => card.modified_time,
      "author" => structured_person(card.author_name, card.author_url, card.author_links)
    }
  end

  defp structured_person(name, url, links) do
    reject_nil(%{
      "@type" => "Person",
      "name" => name,
      "url" => url,
      "sameAs" => if(links != [], do: links)
    })
  end

  defp reject_nil(map), do: Map.reject(map, fn {_key, value} -> is_nil(value) end)

  @doc """
  Renders a tag cloud as a set of linked badges, sized by weight, wrapped
  in its own card with a "Tags" header. Used on both the landing page and
  the post archive page.

  Below the `xl` breakpoint, when no tag is selected yet, the card is kept
  out of the way behind a bare "Filter by tag" toggle button instead of
  always taking up space - picking a tag (or widening past `xl`) reveals
  the full card.
  """
  attr :tag_cloud, :list,
    required: true,
    doc: "a list of {tag_name, weight} tuples; see `ExJagaimoBlog.Tags.normalize_tag_sizes/1`"

  attr :ymd, :map,
    default: %{},
    doc: "the currently active year/month/day filter, if any, so tag links can preserve it"

  attr :selected_tags, :list,
    default: [],
    doc: "tag names currently filtered on, so they can be shown as removable and excluded below"

  attr :class, :any, default: nil, doc: "extra classes for the outermost wrapper, e.g. spacing"

  def tag_cloud(assigns) do
    ~H"""
    <div :if={@tag_cloud != []} class={@class}>
      <%= if @selected_tags == [] do %>
        <div class="hidden xl:block">
          <.tag_cloud_card tag_cloud={@tag_cloud} selected_tags={@selected_tags} ymd={@ymd} />
        </div>

        <details class="xl:hidden">
          <summary class="btn btn-sm btn-outline btn-warning list-none gap-2">
            <span class="hero-tag size-4" aria-hidden="true"></span>
            {gettext("Filter by tag")}
          </summary>
          <.tag_cloud_card tag_cloud={@tag_cloud} selected_tags={@selected_tags} ymd={@ymd} class="mt-3" />
        </details>
      <% else %>
        <.tag_cloud_card tag_cloud={@tag_cloud} selected_tags={@selected_tags} ymd={@ymd} />
      <% end %>
    </div>
    """
  end

  attr :tag_cloud, :list, required: true
  attr :selected_tags, :list, required: true
  attr :ymd, :map, required: true
  attr :class, :any, default: nil

  defp tag_cloud_card(assigns) do
    ~H"""
    <div class={["card bg-warning/10", @class]}>
      <div class="card-body">
        <h2 class="card-title text-lg text-warning">{gettext("Tags")}</h2>

        <div
          :if={@selected_tags != []}
          class="flex flex-wrap items-center gap-2 mb-3 pb-3 border-b border-warning/30"
        >
          <%= for tag <- @selected_tags do %>
            <span class="badge badge-warning gap-1">
              {tag}
              <.link
                href={tags_path(List.delete(@selected_tags, tag), @ymd)}
                aria-label={gettext("Remove the \"%{tag}\" filter", tag: tag)}
              >
                <span class="hero-x-mark size-3" aria-hidden="true"></span>
              </.link>
            </span>
          <% end %>
        </div>

        <.browseable_tags tag_cloud={@tag_cloud} selected_tags={@selected_tags} ymd={@ymd} />
      </div>
    </div>
    """
  end

  attr :tag_cloud, :list, required: true
  attr :selected_tags, :list, required: true
  attr :ymd, :map, required: true
  attr :class, :any, default: nil

  defp browseable_tags(assigns) do
    ~H"""
    <div class={["flex flex-wrap items-center gap-2", @class]}>
      <%= for {tag, weight} <- @tag_cloud, tag not in @selected_tags do %>
        <.link
          href={tags_path(@selected_tags ++ [tag], @ymd)}
          class={
            "badge border-warning text-warning-content bg-warning/60 hover:bg-warning/80 active:bg-warning transition-colors #{tag_badge_size_class(weight)}"
          }
        >
          {tag}
        </.link>
      <% end %>
    </div>
    """
  end

  defp tags_path([], ymd), do: "/archive#{date_query_string(ymd)}"

  defp tags_path(tags, ymd) do
    encoded_tags =
      Enum.map_join(tags, "/", fn tag -> URI.encode(tag, &URI.char_unreserved?/1) end)

    "/archive/tags/#{encoded_tags}#{date_query_string(ymd)}"
  end

  defp date_query_string(ymd) when ymd == %{}, do: ""
  defp date_query_string(ymd), do: "?" <> URI.encode_query(ymd)

  @doc """
  Maps a tag cloud weight (see `ExJagaimoBlog.Tags.normalize_tag_sizes/1`,
  scaled 0-10) to a daisyUI badge size class, so more-used tags render
  visually larger without relying on raw font-size overrides that would
  overflow a badge's fixed height.
  """
  def tag_badge_size_class(weight) when weight >= 7, do: "badge-lg"
  def tag_badge_size_class(weight) when weight >= 4, do: "badge-md"
  def tag_badge_size_class(weight) when weight >= 1, do: "badge-sm"
  def tag_badge_size_class(_weight), do: "badge-xs"

  ## JS Commands

  def show(js \\ %JS{}, selector) do
    JS.show(js,
      to: selector,
      time: 300,
      transition:
        {"transition-all ease-out duration-300",
         "opacity-0 translate-y-4 sm:translate-y-0 sm:scale-95",
         "opacity-100 translate-y-0 sm:scale-100"}
    )
  end

  def hide(js \\ %JS{}, selector) do
    JS.hide(js,
      to: selector,
      time: 200,
      transition:
        {"transition-all ease-in duration-200", "opacity-100 translate-y-0 sm:scale-100",
         "opacity-0 translate-y-4 sm:translate-y-0 sm:scale-95"}
    )
  end

  @doc """
  Translates an error message using gettext.
  """
  def translate_error({msg, opts}) do
    # When using gettext, we typically pass the strings we want
    # to translate as a static argument:
    #
    #     # Translate the number of files with plural rules
    #     dngettext("errors", "1 file", "%{count} files", count)
    #
    # However the error messages in our forms and APIs are generated
    # dynamically, so we need to translate them by calling Gettext
    # with our gettext backend as first argument. Translations are
    # available in the errors.po file (as we use the "errors" domain).
    if count = opts[:count] do
      Gettext.dngettext(ExJagaimoBlogWeb.Gettext, "errors", msg, msg, count, opts)
    else
      Gettext.dgettext(ExJagaimoBlogWeb.Gettext, "errors", msg, opts)
    end
  end

  @doc """
  Translates the errors for a field from a keyword list of errors.
  """
  def translate_errors(errors, field) when is_list(errors) do
    for {^field, {msg, opts}} <- errors, do: translate_error({msg, opts})
  end

  @doc """
  The cookie-consent accept/reject form: posts to `CookieConsentController`,
  which sets the `cookie_consent` cookie and redirects back to
  `:return_to`. Shared by the banner in root.html.heex and the Cookie
  Policy page (the latter is how a visitor who dismissed the banner can
  still change their mind later).

  The `js-cookie-consent-form` class and `data-*` attributes are read by
  assets/js/cookie_consent.js, which progressively enhances this form to
  submit via fetch and update the page in place -- the plain form
  post/redirect above is the fallback for when that JS hasn't run.
  """
  attr :return_to, :string, required: true

  attr :current_status, :string,
    default: nil,
    doc: "the visitor's current cookie_consent cookie value (\"accepted\", \"rejected\", or nil)"

  attr :google_analytics, :string,
    default: nil,
    doc:
      "this blog's Google Analytics id, if set -- lets the JS enhancement start/stop gtag.js immediately on consent change"

  def cookie_consent_form(assigns) do
    ~H"""
    <.form
      for={%{}}
      as={:cookie_consent}
      action={~p"/cookie-consent"}
      method="post"
      class="js-cookie-consent-form flex items-center gap-2 flex-wrap"
      data-google-analytics={@google_analytics}
      data-check-label={dgettext("legal", "Currently selected")}
      data-status-accepted-text={dgettext("legal", "You have accepted non-essential cookies.")}
      data-status-rejected-text={dgettext("legal", "You have rejected non-essential cookies.")}
      data-status-pending-text={
        dgettext("legal", "You haven't made a choice about non-essential cookies yet.")
      }
    >
      <input type="hidden" name="return_to" value={@return_to} />
      <button
        type="submit"
        name="status"
        value="rejected"
        class="btn btn-sm btn-ghost inline-flex items-center gap-1"
      >
        {dgettext("legal", "Reject non-essential cookies")}
        <span
          :if={@current_status == "rejected"}
          role="img"
          aria-label={dgettext("legal", "Currently selected")}
          class="hero-check-circle-solid size-8 text-success"
          data-cookie-consent-check
        >
        </span>
      </button>
      <button
        type="submit"
        name="status"
        value="accepted"
        class="btn btn-sm btn-primary inline-flex items-center gap-1"
      >
        {dgettext("legal", "Accept non-essential cookies")}
        <span
          :if={@current_status == "accepted"}
          role="img"
          aria-label={dgettext("legal", "Currently selected")}
          class="hero-check-circle-solid size-8 text-white"
          data-cookie-consent-check
        >
        </span>
      </button>
    </.form>
    """
  end
end
