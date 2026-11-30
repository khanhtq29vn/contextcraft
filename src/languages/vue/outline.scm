[(doctype) (start_tag) (end_tag) (self_closing_tag) (interpolation)] @header.start @header.end
(text) @extra
(comment) @doc

[(start_tag) (self_closing_tag)] @dependency
[(script_element (raw_text) @dependency @embedded.script) (style_element (raw_text) @dependency @embedded.style)]

(interpolation (raw_text) @embedded.expression)
(directive_attribute (quoted_attribute_value (attribute_value) @embedded.directive))
