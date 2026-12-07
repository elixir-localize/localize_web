defmodule Localize.HTML.LanguageSwitcher do
  @moduledoc """
  A language switcher: links to the same page in each of its languages.

  `links/2` takes the map of locale to URL that `Localize.HTML.Hreflang.links/2` takes, or a list in the order the languages are to be shown, and returns one entry for each language, with its name written in that language and cased for a menu, "Français" or "العربية", its `lang` and `dir`, and whether it is the page's current language. An application with markup of its own renders the entries; `language_switcher/1` renders them as a `<nav>` of links.

  Each name is written in its own language, so a reader finds their language whatever language the page is in, and each link carries that language's `lang` and `dir`, so a screen reader reads it in the right voice and Arabic or Persian runs right to left. The names come from each language's own data, which naming never loads. A language that is not one of Localize's `:supported_locales`, such as `fa`, is named in itself ("فارسی") once its data is in Localize's cache and the application has loaded it with `Localize.Locale.load_and_store/1`, once when it starts, and in the default locale's language until then. Localize downloads no locale at run time unless `:allow_runtime_locale_download` is `true`, so put the data there when the application is built, with `mix localize.download_locales fa`.

  ### Examples

      iex> {:ok, entries} =
      ...>   Localize.HTML.LanguageSwitcher.links(
      ...>     %{"x-default" => "/about", en: "/en/about", fr: "/fr/a-propos"},
      ...>     current: :fr
      ...>   )
      iex> Enum.map(entries, &{&1.name, &1.current?})
      [{"English", false}, {"Français", true}]

  """

  alias Localize.HTML.{Document, Options}

  require Localize.HTML.Optional

  @x_default "x-default"

  @typedoc "One language of a page, as `links/2` returns it."
  @type entry :: %{
          locale: String.t(),
          url: String.t(),
          name: String.t(),
          lang: String.t(),
          dir: String.t(),
          current?: boolean(),
          data: map()
        }

  @doc """
  Returns an entry for each language of a page.

  ### Arguments

  * `urls` is the page's URL in each of its languages, as a map of locale to URL, or as a list whose order the entries keep. An element of the list is a `{locale, url}` pair, or a map with `:locale` and `:url` keys whose other keys, such as the page's title in that language, are returned in the entry's `:data`. A locale is any term `Localize.validate_locale/1` accepts. The locale `"x-default"`, which `Localize.HTML.Hreflang.links/2` takes for the fallback page, names no language and is left out.

  * `options` is a keyword list of options.

  ### Options

  * `:current` is the locale the page is in. The entry it matches, as `Localize.Plug.PutLocale` matches a locale against the supported ones, is the current one, so `fr-CA` marks `fr`. The default is `Localize.get_locale/0`.

  ### Returns

  * `{:ok, entries}`, in the order of a list, or sorted by name in the collation of the current locale for a map, each a map with `:locale` (the canonical BCP 47 tag), `:url`, `:name` (the language's name in itself, cased for a menu), `:lang`, `:dir` (`"ltr"` or `"rtl"`), `:current?` and `:data` (the other keys of a map element, else an empty map), or

  * `{:error, exception}` when `urls` is not a map or a list, an element of a list is not a pair or a map with `:locale` and `:url`, a locale in it is not valid, a URL is not a string, or `:current` is not a valid locale.

  ### Examples

      iex> {:ok, [arabic]} = Localize.HTML.LanguageSwitcher.links(%{ar: "/ar"}, current: :en)
      iex> {arabic.lang, arabic.dir, arabic.current?}
      {"ar", "rtl", false}

      iex> {:ok, entries} =
      ...>   Localize.HTML.LanguageSwitcher.links(
      ...>     [
      ...>       %{locale: "fr", url: "/fr/a-propos", title: "À propos"},
      ...>       %{locale: "en", url: "/about", title: "About"}
      ...>     ],
      ...>     current: :en
      ...>   )
      iex> Enum.map(entries, &{&1.name, &1.data.title, &1.current?})
      [{"Français", "À propos", false}, {"English", "About", true}]

  """
  @spec links(map() | list(), Keyword.t()) :: {:ok, [entry()]} | {:error, Exception.t()}
  def links(urls, options \\ [])

  def links(urls, options) when is_map(urls) and is_list(options) do
    with {:ok, current} <- current_locale(options),
         {:ok, tagged} <- entries(urls) do
      collated =
        tagged
        |> mark_current(current)
        |> Options.collate(& &1.name, current)

      {:ok, collated}
    end
  end

  def links(urls, options) when is_list(urls) and is_list(options) do
    with {:ok, current} <- current_locale(options),
         {:ok, tagged} <- entries(urls) do
      {:ok, mark_current(tagged, current)}
    end
  end

  def links(urls, options) when is_list(options) do
    {:error,
     Localize.InvalidValueError.exception(
       value: urls,
       expected: "a map of locale to URL, or a list of {locale, url} pairs or maps"
     )}
  end

  def links(_urls, options) do
    {:error,
     Localize.InvalidValueError.exception(value: options, expected: "a keyword list of options")}
  end

  defp current_locale(options) do
    options
    |> Keyword.get(:current, Localize.get_locale())
    |> Localize.validate_locale()
  end

  # Each language's entry with its validated tag, in the order given; the
  # tag is kept to find the current entry, and dropped from what is
  # returned.
  defp entries(urls) do
    with {:ok, elements} <- elements(urls) do
      elements
      |> Enum.reject(fn {locale, _url, _data} -> x_default?(locale) end)
      |> Enum.reduce_while({:ok, []}, &add_entry/2)
      |> reversed()
    end
  end

  defp elements(urls) when is_map(urls) do
    {:ok, Enum.map(urls, fn {locale, url} -> {locale, url, %{}} end)}
  end

  defp elements(urls) do
    Enum.reduce_while(urls, {:ok, []}, fn element, {:ok, elements} ->
      case element(element) do
        {:ok, element} -> {:cont, {:ok, [element | elements]}}
        {:error, _exception} = error -> {:halt, error}
      end
    end)
    |> reversed()
  end

  defp element({locale, url}) do
    {:ok, {locale, url, %{}}}
  end

  defp element(%{locale: locale, url: url} = element) when not is_struct(element) do
    {:ok, {locale, url, Map.drop(element, [:locale, :url])}}
  end

  defp element(element) do
    {:error,
     Localize.InvalidValueError.exception(
       value: element,
       expected: "a {locale, url} pair or a map with :locale and :url"
     )}
  end

  defp reversed({:ok, list}) do
    {:ok, Enum.reverse(list)}
  end

  defp reversed({:error, _exception} = error) do
    error
  end

  defp add_entry({locale, url, data}, {:ok, entries}) do
    case entry(locale, url, data) do
      {:ok, entry} -> {:cont, {:ok, [entry | entries]}}
      {:error, _exception} = error -> {:halt, error}
    end
  end

  defp entry(_locale, url, _data) when not is_binary(url) do
    {:error, Localize.InvalidValueError.exception(value: url, expected: "a URL string")}
  end

  defp entry(locale, url, data) do
    with {:ok, tag} <- Localize.validate_locale(locale),
         {:ok, [lang: lang, dir: dir]} <- Document.attributes(tag) do
      {:ok,
       {tag,
        %{
          locale: lang,
          url: url,
          name: own_name(tag, lang),
          lang: lang,
          dir: dir,
          current?: false,
          data: data
        }}}
    end
  end

  # The language's name in itself, cased for a menu, or its tag where it
  # has no name.
  defp own_name(tag, lang) do
    case Localize.Locale.LocaleDisplay.display_name(tag,
           locale: tag,
           capitalization: :ui_list_or_menu
         ) do
      {:ok, name} -> name
      {:error, _exception} -> lang
    end
  end

  # The entry the current locale matches, by the test the plugs apply to a
  # locale in a request, is the current one: the entries' validated tags
  # are matched, and the tag matched is compared with each entry's.
  defp mark_current(tagged, current) do
    tags = Enum.map(tagged, fn {tag, _entry} -> tag end)

    case Localize.AcceptLanguage.supported_match(current, tags) do
      {:ok, matched} ->
        Enum.map(tagged, fn {tag, entry} -> %{entry | current?: same_locale?(tag, matched)} end)

      {:error, _no_match} ->
        Enum.map(tagged, fn {_tag, entry} -> entry end)
    end
  end

  defp same_locale?(%Localize.LanguageTag{} = tag, %Localize.LanguageTag{} = other) do
    tag.canonical_locale_id == other.canonical_locale_id
  end

  # `"x-default"` is the hreflang sentinel for the fallback page, not a
  # language tag, so it is recognised as the sentinel and never validated.
  defp x_default?(locale) do
    locale in [@x_default, :"x-default"]
  end

  Localize.HTML.Optional.when_loaded Phoenix.Component do
    use Phoenix.Component

    require Logger

    @doc """
    Renders a language switcher: a `<nav>` holding a list of links to the page in each of its languages.

    Each link carries `hreflang`, `lang` and `dir`, and the current language's carries `aria-current="page"`. Entries that are not valid are logged and nothing is rendered, so a page still renders.

    ### Arguments

    * `assigns` is the component's assigns, the attributes listed under Attributes.

    ### Returns

    * The rendered `<nav>`, or nothing when an entry is not valid.

    ### Examples

        <Localize.HTML.LanguageSwitcher.language_switcher
          urls={%{en: ~p"/en/about", fr: ~p"/fr/a-propos"}}
          current={@locale}
          label="Language"
        />

    """
    attr(:urls, :any,
      required: true,
      doc:
        "The page's URL in each of its languages, a map or a list as `links/2` takes it. A list keeps its order."
    )

    attr(:current, :any,
      default: nil,
      doc: "The locale the page is in. When it is `nil`, the locale is `Localize.get_locale/0`."
    )

    attr(:navigate, :boolean,
      default: false,
      doc:
        "`true` to link with `navigate`, a live navigation within one live session, and `false` to link with `href`."
    )

    attr(:label, :string,
      default: nil,
      doc:
        "The `aria-label` of the `<nav>`, in the page's language, such as `\"Language\"`. When it is `nil`, the `<nav>` has none."
    )

    attr(:rest, :global, doc: "Any other attribute, such as `class`, is rendered on the `<nav>`.")

    @spec language_switcher(map()) :: Phoenix.LiveView.Rendered.t()
    def language_switcher(assigns) do
      case links(assigns.urls, current: assigns.current || Localize.get_locale()) do
        {:ok, entries} ->
          assigns = assign(assigns, :entries, entries)

          ~H"""
          <nav aria-label={@label} {@rest}>
            <ul>
              <li :for={entry <- @entries}>
                <.link
                  {link_target(entry.url, @navigate)}
                  hreflang={entry.lang}
                  lang={entry.lang}
                  dir={entry.dir}
                  aria-current={entry.current? && "page"}
                >
                  {entry.name}
                </.link>
              </li>
            </ul>
          </nav>
          """

        {:error, exception} ->
          Logger.warning(
            "Localize.HTML.LanguageSwitcher.language_switcher/1: #{Exception.message(exception)}. " <>
              "No language switcher is rendered."
          )

          ~H""
      end
    end

    defp link_target(url, true) do
      %{navigate: url}
    end

    defp link_target(url, false) do
      %{href: url}
    end
  end
end
