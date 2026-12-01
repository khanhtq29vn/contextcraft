(function_statement (script_block) @header.end) @header.start
(class_statement (simple_name) @header.end.inclusive) @header.start
(enum_statement (simple_name) @header.end.inclusive) @header.start
(class_method_definition (script_block) @header.end) @header.start
(class_property_definition) @header.start @header.end
(param_block) @header.start @header.end
(hash_entry (key_expression) @header.start @header.end)
(command) @dependency
(comment) @doc
