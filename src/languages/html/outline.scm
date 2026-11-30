; Preserve document structure. Embedded code is outlined by the language supplement.
[
  (doctype)
  (start_tag)
  (end_tag)
  (self_closing_tag)
] @header.start @header.end

; Keep document titles and headings in the skeleton.
(element
  (start_tag (tag_name) @_tag)
  (text) @extra
  (#match? @_tag "(?i)^(title|h[1-6])$"))

(comment) @doc

[(start_tag) (self_closing_tag)] @dependency

[(script_element (raw_text) @dependency @embedded.script) (style_element (raw_text) @dependency @embedded.style)]
