; Nodes consumed by references.zig, including definitions and outline supplements.
[
  (import_statement)
  (export_statement)
  (function_declaration)
  (class_declaration)
  (variable_declarator)
] @reference

((call_expression function: (_) @_import_function) @reference
  (#any-of? @_import_function "require" "import" "require.resolve"))
