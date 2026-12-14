defmodule Localize.HTML.Hreflang do
  @moduledoc """
  Generates `rel="alternate"` `hreflang` annotations.

  An `hreflang` set is how a site tells search engines and agents which
  locale-specific variants of a page exist, and it is consumed rather than
  negotiated: nothing sends `Accept-Language` on the reader's behalf, so the
  declaration is the only signal.

  Which is why it is validated here rather than emitted verbatim. A malformed
  annotation is *silently* ignored by every consumer, so the failure never
  shows up in production — the site simply looks monolingual. Every locale is
  therefore validated and rendered in its canonical BCP 47 form, and every URL
  must be fully qualified.

  * `alternates/2` returns the validated set as a list of `{hreflang, url}`
    pairs, for an application that builds its own head tags or sitemap. Given
    a list of pairs it keeps their order; given a map it sorts them.

  * `links/2` renders the same set as `link` tags.

  By default one entry that is not valid fails the set. With `invalid: :skip`
  it is logged and left out, so a page whose list of languages comes from
  data keeps the annotations of the entries that are valid.

  """

  alias Localize.RelativeUrlError

  require Logger

  # The hreflang spec reserves this for the page shown to readers whose locale
  # matches nothing else. It is not a language tag and must not be
  # canonicalised: Localize parses it as a private-use subtag and returns
  # "-x-default".
  @x_default "x-default"
  @invalid_modes [:error, :skip]

  @doc """
  Returns the validated `hreflang` set for a page's URL in each of its locales.

  ### Arguments

  * `alternates` is a map of locale to fully-qualified URL, or a list of
    `{locale, url}` pairs whose order the set keeps, such as a site's own
    order of its languages. A locale may be any term
    `Localize.validate_locale/1` accepts, or the string `"x-default"` to
    designate the fallback variant. `nil` is an empty set.

  * `options` is a keyword list of options.

  ### Options

  * `:canonicalize` determines whether locales are rendered in canonical BCP 47
    form — `"es_MX"` becomes `"es-MX"`, `"en-us"` becomes `"en-US"`. The
    default is `true`. Set it to `false` to emit exactly what was supplied.

  * `:invalid` is `:error` or `:skip`, and says what an entry whose locale is
    not recognised or whose URL is not fully qualified does. With `:error`,
    the default, it fails the set. With `:skip` it is logged as a warning and
    left out.

  ### Returns

  * `{:ok, alternates}` where `alternates` is a list of `{hreflang, url}`
    pairs, both strings: in the order of a list, and for a map sorted by
    `hreflang` with `"x-default"` last, or

  * `{:error, exception}` if, under `invalid: :error`, a locale is not
    recognised or a URL is not fully qualified, or if `alternates` is not a
    map or a list of pairs, or an option is not valid.

  ### Examples

      iex> Localize.HTML.Hreflang.alternates(%{
      ...>   "x-default" => "https://example.com/",
      ...>   "es_MX" => "https://example.com/mx/",
      ...>   en: "https://example.com/"
      ...> })
      {:ok,
       [
         {"en", "https://example.com/"},
         {"es-MX", "https://example.com/mx/"},
         {"x-default", "https://example.com/"}
       ]}

      iex> import ExUnit.CaptureLog
      iex> capture_log(fn ->
      ...>   send(self(), Localize.HTML.Hreflang.alternates(
      ...>     %{"es-SP" => "https://example.com/es/", en: "https://example.com/"},
      ...>     invalid: :skip
      ...>   ))
      ...> end) =~ "es-SP"
      true
      iex> receive do: (result -> result)
      {:ok, [{"en", "https://example.com/"}]}

      iex> Localize.HTML.Hreflang.alternates([
      ...>   {"fa", "https://example.com/fa/"},
      ...>   {:en, "https://example.com/"},
      ...>   {"x-default", "https://example.com/"}
      ...> ])
      {:ok,
       [
         {"fa", "https://example.com/fa/"},
         {"en", "https://example.com/"},
         {"x-default", "https://example.com/"}
       ]}

  """
  @spec alternates(map() | [{term(), String.t()}] | nil, keyword()) ::
          {:ok, [{String.t(), String.t()}]} | {:error, Exception.t()}
  def alternates(alternates, options \\ [])

  def alternates(nil, options) do
    with {:ok, _settings} <- settings(options) do
      {:ok, []}
    end
  end

  def alternates(alternates, options) when is_map(alternates) do
    with {:ok, settings} <- settings(options) do
      alternates
      |> Enum.reduce_while({:ok, []}, &add_alternate(&1, &2, settings))
      |> sorted()
    end
  end

  def alternates(alternates, options) when is_list(alternates) do
    with {:ok, settings} <- settings(options),
         :ok <- check_pairs(alternates) do
      alternates
      |> Enum.reduce_while({:ok, []}, &add_alternate(&1, &2, settings))
      |> in_given_order()
    end
  end

  def alternates(alternates, _options) do
    {:error, invalid_alternates(alternates)}
  end

  @doc """
  Builds `link` tags for a page's URL in each of its locales.

  ### Arguments

  * `alternates` is a map of locale to fully-qualified URL, or a list of
    `{locale, url}` pairs, as `alternates/2` takes it.

  * `options` is a keyword list of options.

  ### Options

  * `:canonicalize` and `:invalid` are as `alternates/2` takes them.

  ### Returns

  * `{:ok, safe}` where `safe` is rendered HTML, one `link` tag for each pair
    `alternates/2` returns, in its order, or

  * `{:error, exception}` as `alternates/2` returns it.

  ### Examples

      iex> {:ok, {:safe, html}} = Localize.HTML.Hreflang.links(%{
      ...>   en: "https://example.com/",
      ...>   de: "https://example.com/de/"
      ...> })
      iex> IO.iodata_to_binary(html) =~ ~s|hreflang="de"|
      true

      # Underscores are canonicalised; BCP 47 requires a hyphen
      iex> {:ok, {:safe, html}} = Localize.HTML.Hreflang.links(%{"es_MX" => "https://example.com/mx/"})
      iex> IO.iodata_to_binary(html) =~ ~s|hreflang="es-MX"|
      true

      # A locale that does not exist is an error, not silent bad markup
      iex> Localize.HTML.Hreflang.links(%{"es-SP" => "https://example.com/es/"})
      {:error, %Localize.InvalidLocaleError{locale_id: "es-SP"}}

      # So is a relative URL, which every consumer ignores
      iex> {:error, error} = Localize.HTML.Hreflang.links(%{de: "/de/"})
      iex> error.__struct__
      Localize.RelativeUrlError

  """
  @spec links(map() | [{term(), String.t()}] | nil, keyword()) ::
          {:ok, Phoenix.HTML.safe()} | {:error, Exception.t()}
  def links(alternates, options \\ []) do
    with {:ok, pairs} <- alternates(alternates, options) do
      tags = Enum.map(pairs, &link_tag/1)
      {:ok, {:safe, Enum.intersperse(tags, ?\n)}}
    end
  end

  defp link_tag({hreflang, url}) do
    {:safe, tag} =
      PhoenixHTMLHelpers.Tag.tag(:link, href: url, rel: "alternate", hreflang: hreflang)

    tag
  end

  defp settings(options) do
    if Keyword.keyword?(options) do
      invalid_mode(Keyword.get(options, :invalid, :error), options)
    else
      {:error,
       Localize.InvalidValueError.exception(value: options, expected: "a keyword list of options")}
    end
  end

  defp invalid_mode(mode, options) when mode in @invalid_modes do
    {:ok, %{invalid: mode, canonicalize?: Keyword.get(options, :canonicalize, true) != false}}
  end

  defp invalid_mode(mode, _options) do
    {:error,
     Localize.InvalidValueError.exception(
       value: mode,
       expected: "one of #{inspect(@invalid_modes)} for the :invalid option"
     )}
  end

  defp add_alternate({locale, url}, {:ok, pairs}, settings) do
    case alternate(locale, url, settings.canonicalize?) do
      {:ok, pair} -> {:cont, {:ok, [pair | pairs]}}
      {:error, exception} -> invalid_alternate(exception, pairs, settings.invalid)
    end
  end

  defp invalid_alternate(exception, _pairs, :error) do
    {:halt, {:error, exception}}
  end

  defp invalid_alternate(exception, pairs, :skip) do
    Logger.warning(
      "Localize.HTML.Hreflang: an alternate is left out: #{Exception.message(exception)}"
    )

    {:cont, {:ok, pairs}}
  end

  # Sorted so the output is stable across runs, with x-default last because
  # it is the fallback rather than one of the alternatives.
  defp sorted({:ok, pairs}) do
    {:ok, Enum.sort_by(pairs, fn {hreflang, url} -> {hreflang == @x_default, hreflang, url} end)}
  end

  defp sorted({:error, exception}) do
    {:error, exception}
  end

  # A list keeps the order it was given in; the pairs were gathered in
  # reverse.
  defp in_given_order({:ok, pairs}) do
    {:ok, Enum.reverse(pairs)}
  end

  defp in_given_order({:error, exception}) do
    {:error, exception}
  end

  defp check_pairs(alternates) do
    case Enum.reject(alternates, &pair?/1) do
      [] -> :ok
      [_ | _] -> {:error, invalid_alternates(alternates)}
    end
  end

  defp pair?({_locale, _url}) do
    true
  end

  defp pair?(_element) do
    false
  end

  defp invalid_alternates(alternates) do
    Localize.InvalidValueError.exception(
      value: alternates,
      expected: "a map of locale to fully-qualified URL, or a list of {locale, url} pairs"
    )
  end

  defp alternate(locale, url, canonicalize?) do
    with {:ok, hreflang} <- hreflang(locale, canonicalize?),
         {:ok, url} <- qualified_url(url, hreflang) do
      {:ok, {hreflang, url}}
    end
  end

  defp hreflang(locale, _canonicalize?) when locale in [@x_default, :"x-default"] do
    {:ok, @x_default}
  end

  defp hreflang(locale, true) do
    canonical(locale)
  end

  defp hreflang(locale, false) when is_binary(locale) or is_atom(locale) do
    validated(locale, to_string(locale))
  end

  defp hreflang(%Localize.LanguageTag{} = locale, false) do
    validated(locale, Localize.LanguageTag.to_string(locale))
  end

  defp hreflang(locale, false) do
    canonical(locale)
  end

  # Validation alone is not enough. `"es_MX"` validates — Localize accepts the
  # POSIX spelling — but BCP 47, and therefore hreflang, requires a hyphen.
  defp canonical(locale) do
    case Localize.validate_locale(locale) do
      {:ok, validated} -> {:ok, Localize.LanguageTag.to_string(validated)}
      {:error, exception} -> {:error, exception}
    end
  end

  defp validated(locale, rendered) do
    case Localize.validate_locale(locale) do
      {:ok, _validated} -> {:ok, rendered}
      {:error, exception} -> {:error, exception}
    end
  end

  defp qualified_url(url, locale) when is_binary(url) do
    case URI.parse(url) do
      %URI{scheme: scheme, host: host} when scheme in ["http", "https"] and is_binary(host) ->
        {:ok, url}

      _relative ->
        {:error, RelativeUrlError.exception(url: url, locale: locale)}
    end
  end

  defp qualified_url(%URI{} = url, locale) do
    qualified_url(URI.to_string(url), locale)
  end

  defp qualified_url(url, locale) do
    {:error, RelativeUrlError.exception(url: inspect(url), locale: locale)}
  end
end
