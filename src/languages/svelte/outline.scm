[
  (doctype) (start_tag) (end_tag) (self_closing_tag)
  (expression) (expression_tag) (html_tag) (render_tag) (const_tag) (debug_tag)
  (if_start) (else_if_start) (else_start) (if_end)
  (each_start) (each_end) (await_start) (then_start) (catch_start) (await_end)
  (key_start) (key_end) (snippet_start) (snippet_end)
] @header.start @header.end
(text) @extra
(comment) @doc

[(start_tag) (self_closing_tag)] @dependency
[(script_element (raw_text) @dependency @embedded.script) (style_element (raw_text) @dependency @embedded.style)]

(expression (svelte_raw_text) @embedded.expression)
(if_start condition: (svelte_raw_text) @embedded.expression)
(else_if_start condition: (svelte_raw_text) @embedded.expression)
(each_start identifier: (svelte_raw_text) @embedded.expression)
(html_tag (svelte_raw_text) @embedded.expression)
(render_tag (svelte_raw_text) @embedded.expression)
(const_tag (svelte_raw_text) @embedded.expression)
