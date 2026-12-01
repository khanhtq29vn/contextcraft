[(doctype) (start_tag) (end_tag) (self_closing_tag)] @header.start @header.end
(text) @extra
(comment) @doc
[(start_tag) (self_closing_tag)] @dependency
(frontmatter (frontmatter_js_block) @embedded.frontmatter)
(script_element (raw_text) @dependency @embedded.script)
(style_element (raw_text) @dependency @embedded.style)
(attribute_interpolation (attribute_js_expr) @embedded.expression)
(html_interpolation) @embedded.template
