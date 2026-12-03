defmodule Localize.AcceptLanguage do
  @moduledoc """
  Parses HTTP `Accept-Language` headers and finds the best matching locale.

  The `Accept-Language` header is parsed per [RFC 2616](https://www.rfc-editor.org/rfc/rfc2616#section-14.4) into quality-tagged language tags which are then matched against the supported locales. The primary entry point is `best_match/2` which returns the highest-quality tag that matches a supported locale: one configured for Localize, or one in a list given with the `:supported` option.

  """

  @doc """
  Tokenizes an `Accept-Language` header string into a list of
  `{quality, language_range}` tuples sorted by quality descending.

  Each language range is returned as the header wrote it, for
  `Localize.validate_locale/1` to validate: a locale is never normalized
  as text.

  ### Arguments

  * `header` is an Accept-Language header string.

  ### Returns

  * A list of `{quality, language_range}` tuples. A `header` that is not a string has no ranges.

  ### Examples

      iex> Localize.AcceptLanguage.tokenize("en-US,en;q=0.9,fr;q=0.8")
      [{1.0, "en-US"}, {0.9, "en"}, {0.8, "fr"}]

  """
  @spec tokenize(term()) :: [{float(), String.t()}]
  def tokenize(header) when is_binary(header) do
    header
    |> String.replace(~r/\s/, "")
    |> String.split(",", trim: true)
    |> Enum.map(&parse_tag/1)
    |> Enum.reject(fn
      :invalid -> true
      {_quality, "*"} -> true
      {_quality, _tag} -> false
    end)
    |> Enum.sort_by(fn {quality, _tag} -> quality end, :desc)
  end

  def tokenize(_header) do
    []
  end

  @doc """
  Parses an `Accept-Language` header and validates each language tag
  against known locales.

  ### Arguments

  * `header` is an Accept-Language header string.

  ### Returns

  * `{:ok, [{quality, result}]}` where `result` is either
    `{:ok, Localize.LanguageTag.t()}` or `{:error, reason}`, or

  * `{:error, exception}` when `header` is not a string.

  ### Examples

      iex> {:ok, results} = Localize.AcceptLanguage.parse("en-US,zh;q=0.8")
      iex> length(results)
      2

  """
  @spec parse(term()) ::
          {:ok, [{float(), {:ok, Localize.LanguageTag.t()} | {:error, term()}}]}
          | {:error, Exception.t()}
  def parse(header) when is_binary(header) do
    results =
      header
      |> tokenize()
      |> Enum.map(fn {quality, tag} ->
        {quality, Localize.validate_locale(tag)}
      end)

    {:ok, results}
  end

  def parse(header) do
    {:error, invalid_header(header)}
  end

  @doc """
  Returns the best matching locale for the given `Accept-Language` header.

  Parses the header and returns the highest-quality language tag that
  matches a supported locale. A tag that only resolves to a supported
  locale by fallback, such as `ja` when no Japanese locale is supported,
  is skipped in favour of the next tag in the header.

  ### Arguments

  * `header` is an Accept-Language header string.

  * `options` is a keyword list of options.

  ### Options

  * `:supported` is the list of locales to match against, for an
    application whose locales are known only at runtime, such as a site
    whose languages are kept in a database. Each entry is a locale
    identifier string or atom, or a `t:Localize.LanguageTag.t/0`, and
    should be a locale Localize is configured for, or its data falls
    back to another locale. The locale returned is the validated
    language tag of the entry that matched, so `en-AU` matched against
    `["en", "de"]` returns the `en` tag, and `pt-BR` matched against
    `["pt-br"]` returns the `pt-BR` tag. To learn which entry was chosen,
    validate the entries with `Localize.validate_locale/1` and compare
    their tags with the one returned.
    The default is the locales configured for Localize, and the locale
    returned is then the one the header asked for, unless the match
    crossed languages (`gsw-CH` served by `de` returns `de`) or the tag
    named no language, when it is the served language with the script
    and territory asked for (`und-AU` returns `en-AU`).

  ### Returns

  * `{:ok, Localize.LanguageTag.t()}`, or

  * `{:error, exception}`: a `Localize.UnknownLocaleError` when no tag matches a supported locale, or a `Localize.InvalidValueError` when `header` is not a string, `options` is not a list or `:supported` is not a list.

  ### Examples

      iex> {:ok, locale} = Localize.AcceptLanguage.best_match("en-US,fr;q=0.8")
      iex> locale.language
      :en

      iex> {:ok, locale} = Localize.AcceptLanguage.best_match("de-CH,fr;q=0.8", supported: ["en", "fr"])
      iex> locale.matched_locale_id
      :fr

  """
  @spec best_match(term(), Keyword.t()) ::
          {:ok, Localize.LanguageTag.t()} | {:error, Exception.t()}
  def best_match(header, options \\ [])

  def best_match(header, options) when is_binary(header) and is_list(options) do
    with {:ok, supported} <- supported_option(options) do
      no_match = {:error, Localize.UnknownLocaleError.exception(locale_id: header)}

      header
      |> tokenize()
      |> Enum.find_value(no_match, fn {_quality, tag} ->
        matched(supported_match(tag, supported))
      end)
    end
  end

  def best_match(header, options) when is_list(options) do
    {:error, invalid_header(header)}
  end

  def best_match(_header, options) do
    {:error, invalid_options(options)}
  end

  defp invalid_header(header) do
    Localize.InvalidValueError.exception(
      value: header,
      expected: "an Accept-Language header string"
    )
  end

  defp invalid_options(options) do
    Localize.InvalidValueError.exception(value: options, expected: "a keyword list of options")
  end

  defp supported_option(options) do
    case Keyword.get(options, :supported) do
      nil ->
        {:ok, nil}

      supported when is_list(supported) ->
        {:ok, supported}

      other ->
        {:error,
         Localize.InvalidValueError.exception(
           value: other,
           expected: "a list of locales for the :supported option"
         )}
    end
  end

  # A tag's supported locale, when it matches one: within
  # `Localize.LanguageTag.default_distance/0`, the threshold
  # `Localize.validate_locale/1` negotiates by, so a match here is a match
  # there.
  #
  # With no list of supported locales, the tag is matched against the
  # locale Localize resolved it to among the configured ones. Localize
  # resolves a tag that matches none to the default locale, which is beyond
  # the threshold, so the test tells a match from that fallback. When CLDR
  # matches across languages, the supported locale is returned, so its
  # language is the one being served.
  #
  # With a list, the validated tag of the entry that matched is returned,
  # so the locale served is one of the caller's own.
  #
  # `Localize.Plug.PutLocale` applies the same test to an identifier in the
  # URL, a form, a cookie, the session or the host, so that the header and
  # the other sources agree on what counts as a locale the application
  # supports.
  @doc false
  def supported_match(tag, nil) do
    with {:ok, requested} <- Localize.validate_locale(tag),
         {:ok, locale_id, _distance} <-
           Localize.LanguageTag.best_match(
             requested,
             [requested.matched_locale_id],
             Localize.LanguageTag.default_distance()
           ),
         {:ok, served} <- Localize.validate_locale(locale_id) do
      {:ok, presented_locale(requested, served)}
    end
  end

  def supported_match(tag, supported) when is_list(supported) do
    with {:ok, entry} <- supported_entry(tag, supported) do
      served_locale(entry)
    end
  end

  # The entry of `supported`, as given, that a tag matches, for a caller that
  # needs the entry itself, such as `Localize.Routes.Prefix`, which writes an
  # entry as a path prefix.
  @doc false
  def supported_entry(tag, supported) when is_list(supported) do
    with {:ok, requested} <- Localize.validate_locale(tag) do
      closest_supported(requested, supported)
    end
  end

  # A distance given to `Localize.LanguageTag.best_match/3` is strict, the
  # root locale included, so a tag with no supported locale within it is an
  # error rather than the first entry.
  defp closest_supported(requested, supported) do
    case Localize.LanguageTag.best_match(
           requested,
           supported,
           Localize.LanguageTag.default_distance()
         ) do
      {:ok, entry, _distance} ->
        {:ok, entry}

      {:error, _no_match} = error ->
        error
    end
  end

  # An entry that is already a validated tag is returned as it stands.
  defp served_locale(%Localize.LanguageTag{matched_locale_id: locale_id} = locale)
       when not is_nil(locale_id) do
    {:ok, locale}
  end

  defp served_locale(entry) do
    Localize.validate_locale(entry)
  end

  # The request as asked for, `en-US` served by `en`, unless the match
  # crossed languages, `gsw-CH` served by `de`, when the served locale is
  # presented so that its language is the one the page is in. The language
  # compared is the one requested, not the maximized one. A request that
  # names no language, such as `und-AU` from an `.au` host, is presented in
  # the served language with the script and territory it asked for: `en-AU`.
  defp presented_locale(requested, %Localize.LanguageTag{language: served_language} = served) do
    case Localize.LanguageTag.requested_subtags(requested) do
      {:ok, {^served_language, _script, _territory, _variants}} ->
        requested

      {:ok, {:und, script, territory, variants}} ->
        regional_locale(served, {served_language, script, territory, variants})

      _other ->
        served
    end
  end

  defp regional_locale(served, {_language, nil, nil, []}) do
    served
  end

  defp regional_locale(served, subtags) do
    case Localize.validate_locale(subtags) do
      {:ok, regional} -> regional
      {:error, _exception} -> served
    end
  end

  # `Enum.find_value/3` takes any value but `nil` or `false` as found, so a
  # tag that matches no supported locale answers `nil`.
  defp matched({:ok, _locale} = match) do
    match
  end

  defp matched({:error, _no_match}) do
    nil
  end

  # Split a range from its parameters. A well-formed range has at most one
  # weight, but real-world Accept-Language headers sometimes contain
  # duplicates (e.g. `"ja;q=0.9;q=0.9"`). Per RFC 9110 §5.3 duplicates are
  # invalid, but a lenient parser takes the first weight and ignores the
  # rest rather than crashing. A parameter name is case-insensitive, so
  # `Q=0.5` is a weight too.
  defp parse_tag(segment) do
    [tag | parameters] = String.split(segment, ";")

    weight = Enum.find(parameters, &weight?/1)

    if is_nil(weight) do
      {1.0, tag}
    else
      weighted(tag, weight)
    end
  end

  defp weight?(<<name, "=", _value::binary>>) when name in [?q, ?Q] do
    true
  end

  defp weight?(_parameter) do
    false
  end

  defp weighted(tag, <<_name, "=", quality::binary>>) do
    case Float.parse(quality) do
      {q, _rest} when q > 0.0 and q <= 1.0 -> {q, tag}
      _invalid -> :invalid
    end
  end
end
