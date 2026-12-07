defmodule Localize.HTML.Optional do
  @moduledoc false

  # Code that needs an optional dependency, kept out of a module that is
  # compiled without it.
  #
  # An `if Code.ensure_loaded?(Phoenix.Component) do ... end` inside a
  # module body does not do that for a block that holds `use`, `import` or
  # `require`: Elixir expands both branches of an `if` whether or not one
  # runs, and expanding any of the three needs the module, so the module
  # that holds the `if` fails to compile wherever the dependency is absent.
  # A macro is given its block unexpanded, and this one returns the block
  # only when the dependency is there.

  @doc false
  defmacro when_loaded(module, do: block) do
    module = Macro.expand(module, __CALLER__)

    if Code.ensure_loaded?(module) do
      block
    end
  end
end
