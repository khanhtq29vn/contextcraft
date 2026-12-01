(package_header) @header.start @header.end @dependency
(import) @import @dependency
(file_annotation) @header.start @header.end
((block_comment) @doc (#match? @doc "^/\\*\\*"))

[
  (class_declaration)
  (object_declaration)
  (companion_object)
  (function_declaration)
  (property_declaration)
  (type_alias)
] @dependency

(user_type) @dependency
(call_expression) @dependency

; Public declaration shapes; function and class bodies stay out of SIGS.
(class_declaration (class_body) @header.end) @header.start
(class_declaration (enum_class_body) @header.end) @header.start
(class_declaration name: (identifier) @header.end.inclusive) @header.start
(object_declaration (class_body) @header.end) @header.start
(companion_object (class_body) @header.end) @header.start
(function_declaration (function_body) @header.end) @header.start
(type_alias) @header.start @header.end
(property_declaration (variable_declaration) @header.start @header.end)

(function_declaration (function_value_parameters) @header.end.inclusive) @header.start
