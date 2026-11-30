(recipe_header) @header.start @header.end @dependency
(alias) @header.start @header.end @dependency
(assignment left: (identifier) @header.start ":=" @header.end.inclusive)
(setting) @header.start @header.end
[(import) (module)] @import @dependency

(attribute) @extra
(comment) @doc
(assignment right: (expression (value (string)))) @extra

(source_file) @dependency
