(class_specifier body: (field_declaration_list) @header.end) @header.start
(namespace_definition body: (declaration_list) @header.end) @header.start
[(alias_declaration) (using_declaration) (access_specifier)] @header.start @header.end
(template_declaration (function_definition body: (compound_statement) @header.end)) @header.start
(template_declaration (class_specifier body: (field_declaration_list) @header.end)) @header.start

(import_declaration) @import
(module_declaration) @header.start @header.end
