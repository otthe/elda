# Elda for Visual Studio Code

Editor support for [Elda](https://github.com/otthe/elda), a simplified
Erlang dialect.

- **Syntax highlighting** for `.elda` files: keywords, `pub` functions,
  module calls, strings with `~p` format placeholders, atoms, variables,
  numbers, maps, binaries and the built-in macros.
- **Erlang habits are flagged:** syntax that Elda replaces, such as
  `andalso`, `orelse`, `div`, `rem`, `of`, `if`, `=:=`, `=/=`, `/=`, `=<`,
  record syntax and unknown macros, is shown as deprecated or invalid, so it
  stands out before you compile.
- **Comments:** `Ctrl+/` (`Cmd+/` on macOS) toggles `#` comments.
- **Brackets:** matching, auto-closing and surrounding for `()`, `[]`, `{}`,
  `<< >>` and strings.
- **Indentation:** the next line is indented after `->`, `case`, `try`,
  `receive`, `begin` and `catch`, and `end`, `catch` and `after` move back
  out.
- **Snippets:** `module`, `pub`, `case`, `receive`, `try`, `fun` and `test`.

## Installing

From a `.vsix` file:

```sh
code --install-extension elda-0.1.0.vsix
```

or in VS Code: Extensions view → `...` menu → *Install from VSIX...*

To build the `.vsix` yourself from this folder:

```sh
npx @vscode/vsce package
```

## Notes

Highlighting is based on patterns, not on the compiler, so a few things
are approximations. A function definition is recognised by `name(` at the
very start of a line, so keep function clauses unindented, as Elda code
normally is. The colours come from your theme; any theme works.

The grammar (`syntaxes/elda.tmLanguage.json`) is a standard TextMate
grammar, so it can also be used by other editors that support TextMate
grammars, such as Sublime Text.
