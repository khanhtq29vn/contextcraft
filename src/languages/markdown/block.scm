; Docstrings
(paragraph) @doc

; Headers
[
  (atx_heading)
  (setext_heading)
] @header.start @header.end

; Skeleton extras
(fenced_code_block) @extra
(indented_code_block) @extra
(link_reference_definition) @extra

; Retain document structure beyond headings and prose.
(pipe_table_header) @header.start @header.end
(pipe_table) @extra
(list_item (paragraph) @extra)
(block_quote (paragraph) @extra)

[(inline) (link_destination)] @dependency

(inline) @embedded.inline
(fenced_code_block (code_fence_content) @embedded.code)

(html_block) @embedded.html
