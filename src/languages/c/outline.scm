(preproc_include) @import
(comment) @doc
(function_definition body: (compound_statement) @header.end) @header.start
(struct_specifier body: (field_declaration_list) @header.end) @header.start
(union_specifier body: (field_declaration_list) @header.end) @header.start
[(type_definition) (enum_specifier) (preproc_def)] @header.start @header.end
(preproc_function_def value: (preproc_arg) @header.end) @header.start
(preproc_function_def !value) @header.start @header.end
(declaration type: (_) @header.end.inclusive) @header.start
(field_declaration type: (_) @header.end.inclusive) @header.start
(declaration declarator: (_) @header.start @header.end)
(field_declaration declarator: (_) @header.start @header.end)
(init_declarator declarator: (_) @header.start @header.end)
