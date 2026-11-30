; Nodes consumed by references.zig, including definitions and outline supplements.
[
  (import_statement)
  (export_statement)
  (import_require_clause)
  (function_declaration)
  (class_declaration)
  (interface_declaration)
  (type_alias_declaration)
  (enum_declaration)
  (variable_declarator)
] @reference

((call_expression function: (_) @_import_function) @reference
  (#any-of? @_import_function "require" "import" "require.resolve"))
