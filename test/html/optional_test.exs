defmodule Localize.HTML.OptionalTest do
  use ExUnit.Case, async: true

  # `when_loaded/2` keeps a block that needs an optional dependency out of a
  # module compiled without it. Each module here is compiled as it would be
  # in an application that does not have the dependency.

  test "leaves out a block whose module is not there, its use included" do
    [{module, _binary}] =
      Code.compile_string("""
      defmodule Localize.HTML.OptionalTest.Without do
        require Localize.HTML.Optional

        def always do
          :ok
        end

        Localize.HTML.Optional.when_loaded Localize.HTML.OptionalTest.NoSuchModule do
          use Localize.HTML.OptionalTest.NoSuchModule

          def only_with_it do
            :ok
          end
        end
      end
      """)

    assert module.always() == :ok
    refute function_exported?(module, :only_with_it, 0)
  end

  test "keeps a block whose module is there" do
    [{module, _binary}] =
      Code.compile_string("""
      defmodule Localize.HTML.OptionalTest.With do
        require Localize.HTML.Optional

        Localize.HTML.Optional.when_loaded Phoenix.Component do
          use Phoenix.Component

          def only_with_it(assigns) do
            ~H"<p>{@text}</p>"
          end
        end
      end
      """)

    assert function_exported?(module, :only_with_it, 1)
  end

  test "the components are defined when Phoenix LiveView is there" do
    for {module, function} <- [
          {Localize.HTML.Document, :html},
          {Localize.HTML.Document, :live_locale},
          {Localize.HTML.LanguageSwitcher, :language_switcher}
        ] do
      assert Code.ensure_loaded?(module)
      assert function_exported?(module, function, 1)
    end
  end
end
