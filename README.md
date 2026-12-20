# Elda - Erlang for everyone!

Elda is a language front-end to the Erlang compiler: the essence of Erlang,
with a more approachable syntax and a developer-friendly toolchain. Elda and
Erlang code can call each other freely and use all of OTP.

> **Status: experiment.** The language may still change between releases.
> Feedback is very welcome.

## At a glance

```elixir
module shapes

# Line breaks replace , ; and .
pub area({circle, R}) -> 3.14159 * R * R
area({rect, W, H}) -> W * H

# 'and' instead of ',' in guards, '%' for remainder, no 'of' after case
pub parity(N) when is_integer(N) and N >= 0 ->
    case N % 2
        0 -> even
        _ -> odd
    end

# '!=' and '//' for not-equal and integer division
pub half(N) when N != 0 -> N // 2

pub describe(Shape) ->
    A = area(Shape)
    Size = case A <= 10
        true -> small
        false -> large
    end
    print("~p has area ~p (~p)", [Shape, A, Size])
    {?MODULE, Size}
```

The same module in Erlang:

```erlang
-module(shapes).
-export([area/1, parity/1, half/1, describe/1]).

%% Line breaks replace , ; and .
area({circle, R}) -> 3.14159 * R * R;
area({rect, W, H}) -> W * H.

parity(N) when is_integer(N), N >= 0 ->
    case N rem 2 of
        0 -> even;
        _ -> odd
    end.

half(N) when N =/= 0 -> N div 2.

describe(Shape) ->
    A = area(Shape),
    Size = case A =< 10 of
        true -> small;
        false -> large
    end,
    io:format("~p has area ~p (~p)~n", [Shape, A, Size]),
    {?MODULE, Size}.
```

## Differences from Erlang

| | Erlang | Elda |
|---|---|---|
| Module | `-module(name).` | `module name` (first line) |
| Behaviour | `-behaviour(gen_server).` | `behaviour gen_server` |
| Export | `-export([f/1]).` | `pub` in front of the function |
| Between expressions | `,` | line break |
| Between clauses | `;` | line break |
| End of function | `.` | line break (next function or end of file) |
| Inside `( )` `[ ]` `{ }` | `,` | `,` (unchanged, always required) |
| Comments | `% text` | `# text` (space after `#` required) |
| `case` | `case X of` | `case X`, clauses on the next lines |
| Short-circuit and / or | `andalso`, `orelse` | `and`, `or` |
| Guard and / or | `,` and `;` | `and`, `or` |
| Equal / not equal | `=:=`, `=/=` | `==`, `!=` (always exact: `1 == 1.0` is false) |
| Less than or equal | `=<` | `<=` |
| Integer division | `div` | `//` |
| Remainder | `rem` | `%` |
| Printing | `io:format("~p~n", [X])` | `print(X)`, `print("~p", [X])` |
| `if` | supported | not supported, use `case` |
| Records | supported | not supported, use maps |
| Macros | `-define` and built-ins | built-ins only (`?MODULE`, `?LINE`, ...) |

Everything else (pattern matching, maps, binaries, funs, `receive`, `try`,
list comprehensions, OTP) works exactly as in Erlang.

A line continues onto the next one when it ends with an operator, `->` or
an opening bracket, or when the next line starts with `end`, `catch`,
`after`, `when` or a closing bracket:

```
Total = Price * Quantity +
        Shipping
```

## Built-in functions

These can be called in any Elda module without a module prefix. Their names
are reserved: a module can't define its own `print/1`, `print/2`,
`inspect/1`, `inspect/2` or `input/1`.

| Function | Does |
|---|---|
| `print(X)` | print a value and a newline (strings as text) |
| `print(Format, Args)` | `io:format` with a newline |
| `inspect(X)`, `inspect(Label, X)` | print a value for debugging and return it |
| `input(Prompt)` | read a line, without the newline (`eof` at end of input) |

## Getting started

Install the `elda` command (requires Erlang/OTP 25 or newer):

```sh
git clone https://github.com/otthe/elda
cd elda
rebar3 escriptize
cp _build/default/bin/elda ~/.local/bin/     # or anywhere on your PATH
```

**Run a single file.** No project needed, and in a single file the
`module` line and `pub` can be left out:

```
# hello.elda
main() ->
    Name = input("What's your name? ")
    print("Hello, ~ts!", [Name])
```

```sh
elda run hello.elda
```

**Create a project:**

```sh
elda new my_app
cd my_app
elda run          # build, then call main() in src/my_app.elda
elda test         # run the tests in test/
elda shell        # interactive shell; files reload when you save them
```

| Command | Does |
|---|---|
| `elda new <name>` | create a project: `elda.toml`, `src/`, `test/` |
| `elda run [args]` | build, then call `main()` (or `main(Args)`) |
| `elda run <file.elda> [args]` | run a single file |
| `elda build` | compile changed files into `_build/` |
| `elda test` | run every `pub` function ending in `_test` in `test/*_tests.elda` |
| `elda shell` | interactive shell; in a project, saved files are recompiled and reloaded while it runs |
| `elda eject` | add `rebar.config` and an `.app.src`, to continue with rebar3 |

Errors point to the exact place in the source:

```
src/my_app.elda:4:28: error: use 'and' instead of ',' in guards
   |
 4 | pub f(X) when is_integer(X), X > 0 -> ok
   |                            ^
```

Tests use the assertions in `elda_test`:

```
module my_app_tests

pub greeting_test() ->
    elda_test:equal("Hello, Ada!", my_app:greeting("Ada"))
```

**In the shell**, call your modules as usual, even their private functions:
`elda shell` builds a separate copy of the project where everything is
exported, so you can try out a helper without making it `pub`. A note
reminds you that such a call only works in the shell. `:m my_app` makes a
module current, so its functions can be called without the prefix:

```
elda> :m my_app
my_app> greeting("Ada")
"Hello, Ada!"
```

Arrow keys, history and the usual editing keys work on Erlang/OTP 26 and
newer. On older versions, run it through `rlwrap` for that: `rlwrap elda shell`.

**For larger projects** with dependencies or releases, use rebar3 with the
[rebar3_elda](https://github.com/otthe/rebar3_elda) plugin. `elda eject`
sets that up for an existing project.

## Known limitations

- A `case` can't be written on a single line: its clauses must start on
  the following lines.
- A guard split over several lines isn't recognised in the clauses of a
  `try` expression; keep those guards on one line.
- No `-spec`, `-type`, `-include` or user-defined macros yet.
- The old prefix form `catch Expr` isn't supported; use `try`.

## License

See [LICENSE](LICENSE).