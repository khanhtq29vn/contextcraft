(program) @dependency
((comment) @doc (#match? @doc "^#'"))
(call function: (identifier) @import.name
  (#match? @import.name "^(library|require|requireNamespace|loadNamespace|source|sys\\.source|import|importFrom|export|exportPattern|S3method|useDynLib)$")) @import

; Top-level function signatures and declared names, without implementation bodies.
(program (binary_operator
  lhs: (identifier) @header.start
  operator: ["<-" "<<-" "="]
  rhs: (function_definition parameters: (parameters) @header.end.inclusive)))
(program (binary_operator
  lhs: (identifier) @header.start @header.end
  operator: ["<-" "<<-" "="]))
