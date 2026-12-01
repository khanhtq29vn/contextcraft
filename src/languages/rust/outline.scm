[(use_declaration) (extern_crate_declaration)] @import
[(line_comment) (block_comment)] @doc
(function_item body: (block) @header.end) @header.start
(struct_item body: (field_declaration_list) @header.end) @header.start
(struct_item ";" @header.end) @header.start
(enum_item body: (enum_variant_list) @header.end) @header.start
(trait_item body: (declaration_list) @header.end) @header.start
(impl_item body: (declaration_list) @header.end) @header.start
(mod_item body: (declaration_list) @header.end) @header.start
(mod_item ";" @header.end) @header.start
[(field_declaration) (enum_variant) (function_signature_item) (type_item) (associated_type)] @header.start @header.end
(const_item type: (_) @header.end.inclusive) @header.start
(static_item type: (_) @header.end.inclusive) @header.start
(macro_definition name: (_) @header.end.inclusive) @header.start
[(attribute_item) (inner_attribute_item)] @extra
