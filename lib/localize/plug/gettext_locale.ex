defmodule Localize.Plug.GettextLocale do
  @moduledoc false

  # Sets the Gettext locale that goes with a Localize locale, for
  # `Localize.Plug.PutLocale`, `Localize.Plug.put_locale_from_session/2` and
  # `Localize.Live.LocalePrefix`, so the three apply one rule.
  #
  # A backend is given the locale among its known locales that the locale
  # matches. Under `:known`, a locale that matches none leaves the backend
  # alone. Under `:always`, such a locale is set as its canonical BCP 47
  # tag: Gettext then returns each message untranslated, and
  # `Gettext.get_locale/1` names the language, for an application that
  # reads the Gettext locale as the current language across languages it
  # translates at runtime.

  @modes [:known, :always]

  @typedoc "Which locales a Gettext backend is given."
  @type mode :: :known | :always

  @doc false
  # The `:gettext_locale` option, `:known` when it is not given.
  @spec mode(Keyword.t()) :: {:ok, mode()} | {:error, Exception.t()}
  def mode(options) do
    case Keyword.get(options, :gettext_locale, :known) do
      mode when mode in @modes ->
        {:ok, mode}

      other ->
        {:error,
         Localize.InvalidValueError.exception(
           value: other,
           expected: "one of #{inspect(@modes)} for the :gettext_locale option"
         )}
    end
  end

  @doc false
  # Sets the locale on each backend, and returns the backends it was not
  # set on, for the caller to report.
  @spec put([module()], Localize.LanguageTag.t(), mode()) :: [module()]
  def put(backends, locale, mode) do
    Enum.reject(backends, &put_backend(&1, locale, mode))
  end

  defp put_backend(backend, locale, mode) do
    case Localize.Locale.gettext_locale_id(locale, backend) do
      {:ok, gettext_locale} ->
        Gettext.put_locale(backend, gettext_locale)
        true

      {:error, _no_match} ->
        put_unknown(backend, locale, mode)
    end
  end

  defp put_unknown(backend, %Localize.LanguageTag{canonical_locale_id: canonical}, :always)
       when not is_nil(canonical) do
    Gettext.put_locale(backend, to_string(canonical))
    true
  end

  defp put_unknown(_backend, _locale, _mode) do
    false
  end
end
