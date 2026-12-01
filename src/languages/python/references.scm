; These are the node kinds handled by references.zig. Capture them during the
; outline query instead of walking every node a second time.
[
  (import_statement)
  (import_from_statement)
  (class_definition)
  (function_definition)
] @reference

; Keep this filter aligned with the import-call forms in references.zig.
((call function: (_) @_import_function) @reference
  (#any-of? @_import_function "__import__" "importlib.import_module"))
