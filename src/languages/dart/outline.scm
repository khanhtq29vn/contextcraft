[(library_import) (library_export) (part_directive) (part_of_directive)] @import @dependency
[(class_declaration body: (_) @header.end)
 (enum_declaration body: (_) @header.end)
 (mixin_declaration body: (_) @header.end)
 (extension_declaration body: (_) @header.end)
 (extension_type_declaration body: (_) @header.end)] @header.start
[(function_declaration signature: (_) @header.end.inclusive)
 (method_declaration signature: (_) @header.end.inclusive)
 (getter_declaration signature: (_) @header.end.inclusive)
 (setter_declaration signature: (_) @header.end.inclusive)] @header.start
[(external_function_declaration) (external_getter_declaration) (external_setter_declaration) (external_variable_declaration) (declaration) (type_alias) (top_level_variable_declaration)] @header.start @header.end
[(comment) (block_comment) (documentation_comment) (documentation_block_comment)] @doc
