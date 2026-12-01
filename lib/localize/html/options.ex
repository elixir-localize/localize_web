defmodule Localize.HTML.Options do
  @moduledoc false

  # Option validation shared by the HTML select helpers. The helpers run
  # on the render path, so every function here returns `{:ok, value}` or
  # `{:error, exception}` and never raises, whatever it is given.

  alias Localize.InvalidValueError

  # The characters `Phoenix.HTML.attributes_escape/1` refuses in an
  # attribute name given as a string: quotes, `>`, `/`, `=`, a space,
  # control characters and DEL.
  @attribute_name ~r/\A[^"'>\/= \x00-\x1F\x7F]+\z/

  @doc false
  # The caller's options merged over the helper's defaults, as a map.
  def merge(options, defaults) when is_list(options) do
    if Keyword.keyword?(options) do
      {:ok, Map.merge(defaults, Map.new(options))}
    else
      invalid(options, :keyword_list)
    end
  end

  def merge(options, _defaults) do
    invalid(options, :keyword_list)
  end

  @doc false
  # Resolves the `:locale` option to a language tag.
  def locale(%{locale: locale} = options) do
    with {:ok, locale} <- Localize.validate_locale(locale) do
      {:ok, Map.put(options, :locale, locale)}
    end
  end

  @doc false
  # Resolves the `:collator` option once the display locale is resolved. The
  # default, `:default`, sorts by the CLDR collation of that locale, reading
  # each item's name with `name`; a caller's collator must be a function of
  # arity 1.
  def collator(%{collator: :default, locale: locale} = options, name) do
    {:ok, Map.put(options, :collator, &collate(&1, name, locale))}
  end

  def collator(options, _name) do
    function(options, :collator)
  end

  @doc false
  # Sorts `items` by the CLDR collation of `locale`, reading each item's
  # name with `name`, so that "Égypte" sorts beside "Égée" in French and
  # Swedish sorts å after z. The collation options are resolved once for the
  # list. The `:identity` display, each name in its own locale, is collated
  # in the current locale. A name that has no sort key, or a locale that has
  # no collation options, sorts by its UTF-8 bytes rather than failing.
  def collate(items, name, :identity) do
    collate(items, name, Localize.get_locale())
  end

  def collate(items, name, locale) do
    case Localize.Collation.Options.from_locale(locale) do
      %Localize.Collation.Options{} = options ->
        Enum.sort_by(items, &collation_key(name.(&1), options))

      {:error, _exception} ->
        Enum.sort_by(items, name)
    end
  end

  defp collation_key(name, options) when is_binary(name) do
    case Localize.Collation.sort_key(name, options) do
      key when is_binary(key) -> key
      {:error, _exception} -> name
    end
  end

  defp collation_key(_name, _options) do
    <<>>
  end

  @doc false
  # Checks that the option is a function of arity 1.
  def function(options, key) do
    case Map.fetch!(options, key) do
      function when is_function(function, 1) -> {:ok, options}
      other -> invalid(other, key, nil, "a function of arity 1")
    end
  end

  @doc false
  # Checks that the option is one of `allowed`.
  def one_of(options, key, allowed) do
    value = Map.fetch!(options, key)

    if value in allowed do
      {:ok, options}
    else
      invalid(value, key, allowed)
    end
  end

  @doc false
  # Validates each element of a list option with `validator`, keeping
  # the validated values in order.
  def list(options, key, validator) do
    case Map.fetch!(options, key) do
      values when is_list(values) ->
        with {:ok, values} <- validate_each(values, validator) do
          {:ok, Map.put(options, key, values)}
        end

      other ->
        invalid(other, key, nil, "a list")
    end
  end

  defp validate_each(values, validator) do
    values
    |> Enum.reduce_while([], fn value, acc ->
      case validator.(value) do
        {:ok, value} -> {:cont, [value | acc]}
        {:error, exception} -> {:halt, {:error, exception}}
      end
    end)
    |> case do
      {:error, exception} -> {:error, exception}
      values -> {:ok, Enum.reverse(values)}
    end
  end

  @doc false
  # Validates an optional value with `validator`; `nil` is kept.
  def optional(options, key, validator) do
    case Map.fetch!(options, key) do
      nil ->
        {:ok, options}

      value ->
        with {:ok, value} <- validator.(value) do
          {:ok, Map.put(options, key, value)}
        end
    end
  end

  @doc false
  # Renders the select tag once the form, the field and every attribute are
  # values `PhoenixHTMLHelpers.Form.select/4` and
  # `Phoenix.HTML.attributes_escape/1` take, so that a bad one is an error
  # rather than a raise on the render path. `:selected` is checked by each
  # helper and passed on as it is.
  def select(form, field, choices, attributes) do
    with :ok <- validate_form(form),
         :ok <- validate_field(field),
         :ok <- validate_attributes(attributes) do
      PhoenixHTMLHelpers.Form.select(form, field, choices, attributes)
    end
  end

  defp validate_form(%Phoenix.HTML.Form{}) do
    :ok
  end

  defp validate_form(form) when is_atom(form) do
    :ok
  end

  defp validate_form(form) do
    invalid(form, :form, nil, "a Phoenix.HTML.Form or an atom")
  end

  defp validate_field(field) when is_atom(field) or is_binary(field) do
    :ok
  end

  defp validate_field(field) do
    invalid(field, :field, nil, "an atom or a string")
  end

  defp validate_attributes([]) do
    :ok
  end

  defp validate_attributes([{key, value} | rest]) do
    if attribute?(key, value) do
      validate_attributes(rest)
    else
      invalid(value, key, nil, "an HTML attribute value")
    end
  end

  defp attribute?(:selected, _value) do
    true
  end

  defp attribute?(:prompt, prompt) do
    prompt?(prompt)
  end

  defp attribute?(_key, value) when is_boolean(value) or is_nil(value) do
    true
  end

  defp attribute?(:id, value) do
    not is_number(value) and value?(value)
  end

  defp attribute?(:class, value) when is_list(value) do
    every?(value, &class?/1)
  end

  defp attribute?(key, value) when key in [:aria, :data, :phx] and is_list(value) do
    nested?(value)
  end

  defp attribute?(_key, value) do
    value?(value)
  end

  # A prompt is its text, or a keyword list of its `:key` text and the
  # option tag's attributes.
  defp prompt?(prompt) when is_binary(prompt) do
    true
  end

  defp prompt?([_ | _] = prompt) do
    Keyword.keyword?(prompt) and is_binary(prompt[:key]) and
      every?(Keyword.delete(prompt, :key), fn {key, value} -> attribute?(key, value) end)
  end

  defp prompt?(_prompt) do
    false
  end

  # A `class` list is joined with spaces, leaving out `nil` and `false`.
  defp class?(entry) when is_nil(entry) or entry == false do
    true
  end

  defp class?(entry) when is_list(entry) do
    every?(entry, &class?/1)
  end

  defp class?(entry) do
    not is_nil(String.Chars.impl_for(entry))
  end

  # `aria`, `data` and `phx` take a keyword list, whose list values are
  # themselves nested attributes.
  defp nested?(entries) do
    every?(entries, &nested_entry?/1)
  end

  defp nested_entry?({key, value}) when is_atom(key) do
    nested_value?(value)
  end

  defp nested_entry?({key, value}) when is_binary(key) do
    Regex.match?(@attribute_name, key) and nested_value?(value)
  end

  defp nested_entry?(_entry) do
    false
  end

  defp nested_value?(value) when is_boolean(value) or is_nil(value) do
    true
  end

  defp nested_value?(value) when is_list(value) do
    nested?(value)
  end

  defp nested_value?(value) do
    value?(value)
  end

  defp value?({:safe, data}) do
    iodata?(data)
  end

  defp value?(value) when is_list(value) do
    iolist?(value, &safe_entry?/1)
  end

  defp value?(value) when is_tuple(value) do
    false
  end

  defp value?(value) do
    not is_nil(Phoenix.HTML.Safe.impl_for(value))
  end

  # An entry of a list value, as `Phoenix.HTML.Safe` escapes it.
  defp safe_entry?({:safe, data}) do
    iodata?(data)
  end

  defp safe_entry?(entry) when is_list(entry) do
    iolist?(entry, &safe_entry?/1)
  end

  defp safe_entry?(entry) do
    byte_or_binary?(entry)
  end

  defp iodata?(data) when is_list(data) do
    iolist?(data, &iodata?/1)
  end

  defp iodata?(data) do
    byte_or_binary?(data)
  end

  defp byte_or_binary?(entry) when is_integer(entry) and entry in 0..255 do
    true
  end

  defp byte_or_binary?(entry) do
    is_binary(entry)
  end

  # `Enum.all?/2` for a list from the caller, which may be improper: an
  # improper tail is not valid.
  defp every?([], _predicate) do
    true
  end

  defp every?([head | tail], predicate) do
    predicate.(head) and every?(tail, predicate)
  end

  defp every?(_tail, _predicate) do
    false
  end

  # The same for iodata, whose tail may be a binary.
  defp iolist?([], _predicate) do
    true
  end

  defp iolist?([head | tail], predicate) do
    predicate.(head) and iolist?(tail, predicate)
  end

  defp iolist?(tail, _predicate) do
    is_binary(tail)
  end

  @doc false
  def invalid(value, expected, allowed \\ nil, label \\ nil) do
    {:error,
     InvalidValueError.exception(
       value: value,
       expected: label || expected,
       allowed_values: allowed,
       context:
         if label do
           expected
         end
     )}
  end
end
