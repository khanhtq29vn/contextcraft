; Plain reference keys can be filtered without allocating decoded strings.
((pair key: (string (string_content) @_reference_key)) @reference
  (#any-of? @_reference_key "$ref" "$schema"))

; Escapes may decode into a reference key. Let references.zig validate them.
(pair key: (string (escape_sequence))) @reference
