# Credo configuration for Localize.Web.
#
# Mirrors the Localize policy: strict, with `Design.AliasUsage`
# disabled. Web code fully qualifies many calls because module names
# such as `Localize.LanguageTag` read more clearly at the call site than
# an alias, and because trailing segments such as `List` and `String`
# shadow the standard library when aliased. Alias submodules
# opportunistically where the trailing segment does not clash, never as
# a bulk conversion.
%{
  configs: [
    %{
      name: "default",
      strict: true,
      files: %{
        included: ["lib/", "test/"]
      },
      checks: %{
        disabled: [
          {Credo.Check.Design.AliasUsage, []}
        ],
        extra: [
          # Test support modules are scaffolding — controllers, a Gettext
          # backend, an endpoint — and do not need moduledocs.
          {Credo.Check.Readability.ModuleDoc, files: %{excluded: ["test/"]}}
        ]
      }
    }
  ]
}
