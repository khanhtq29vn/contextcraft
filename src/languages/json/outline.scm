; Keys and separators form a structural outline, not executable JSON.
(pair
  key: (string) @header.start
  ":" @header.end.inclusive)

; Keep scalar properties and array entries in the skeleton.
(pair
  value: [(string) (number) (true) (false) (null)]) @extra

(array
  [(string) (number) (true) (false) (null)] @extra)

; Preserve container structure in both outline tiers.
(object ["{" "}"] @header.start @header.end)
(array ["[" "]"] @header.start @header.end)
