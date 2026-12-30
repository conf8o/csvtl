locals = [
  header_line: 1,
  date: 1,
  date: 2,
  outcome: 1,
  text: 1,
  integer: 1,
  integer: 2,
  from: 1,
  to: 1,
  resolve: 2
]

[
  locals_without_parens: locals,
  export: [locals_without_parens: locals],
  inputs: ["{mix,.formatter}.exs", "{config,lib,test}/**/*.{ex,exs}"]
]
