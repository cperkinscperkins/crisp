# Common Lisp Utilities for Crisp Macros

This document lists the Common Lisp symbols that are explicitly exported to the `CRISP-LANGUAGE` package for use in `defmacro` bodies.

> [!IMPORTANT]
> This list MUST may kept in sync with the `(defpackage :crisp-language ...)` definition in `src/package.lisp`.

## Lambda List Keywords
- `&optional`
- `&key`
- `&rest`
- `&body` (Added for macro definitions)

## Control Flow
- `progn`: For grouping forms in macro expansions.
- `if`, `when`, `unless`, `cond`, `case`: Standard conditionals.

## List Manipulation
- `list`, `list*`
- `cons`
- `car`, `cdr`, `first`, `rest`
- `second`, `third`, `fourth`, `fifth`, `sixth`, `seventh`, `eighth`, `ninth`, `tenth`
- `nth`
- `reverse`
- `append`
- `length`
- `mapcar`, `mapc`

## Symbols and Strings
- `gensym`: Essential for hygienic macros.
- `intern`: Creating new symbols.
- `symbol-name`
- `string`: Converting to string.
- `concatenate`: String concatenation.
- `format`: String formatting (often used with `intern` to make new names).

## Predicates
- `null`: Checks for nil/empty list.
- `atom`: Checks if `x` is not a cons cell.
- `consp`: Checks if `x` is a cons cell.
- `listp`: Checks if `x` is a list (cons or nil).
- `symbolp`: Checks if `x` is a symbol.

## Logic
- `not`
- `and`
- `or`

## Compile-time parameters (`def-parameter`) in a macro body
A `def-parameter` name is replaced by its value as the source is read, so a macro's own logic sees a
plain Lisp number: `` (if (> UNROLL 2) `(* ,e GAIN) `(+ ,e GAIN)) `` picks an expansion by `UNROLL`.
- **Give a parameter used in macro logic an unsuffixed default** (`3`, `2.0`, not `3u` / `2.0d`): to Lisp a
  suffixed token such as `3u` is a symbol, and the compiler refuses it with *a macro's own logic needs an
  unsuffixed default*.
- **Bool parameters** (`true` / `false`) cannot be tested by macro logic; put `#+NAME` / `#-NAME` around the
  forms instead.
- Inside the backquote any parameter may be used, suffixed or not; an unquoted `,GAIN` gives its value.
- See writing-crisp.md §20 and the def-parameter section of ideal_001.md (Endeavour 230).
