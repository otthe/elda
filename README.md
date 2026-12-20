# Elda

Elda is an Erlang dialect, that tries to preserve the essence of Erlang while making the syntax more approachable for newcomers. 
Elda and Erlang code can call each other freely and use all of OTP

> **Status: preview.** The language may still change between releases.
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
    println("~p has area ~p (~p)", [Shape, A, Size])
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
| Printing | `io:format("~p~n", [X])` | `println(X)`, `println("~p", [X])` |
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

These can be called in any Elda module without a module prefix:

| Function | Does |
|---|---|
| `println(X)`, `print(X)` | print a value (strings as text), with or without a newline |
| `println(Format, Args)` | `io:format` with a newline |
| `inspect(X)`, `inspect(Label, X)` | print a value for debugging and return it |
| `input(Prompt)` | read a line, without the newline |
| `read_int(Prompt)`, `read_number(Prompt)` | read a number, asking again on invalid input |
| `confirm(Prompt)` | ask a yes/no question, returns `true` or `false` |

## Getting started

**In a rebar3 project** (recommended): use the
[rebar3_elda](https://github.com/otthe/rebar3_elda) plugin. `.elda` files
in `src/` are then compiled by `rebar3 compile`, next to your `.erl` files.

**To try it quickly:**

```sh
git clone https://github.com/otthe/elda
cd elda
rebar3 shell
```

```erlang
1> elda:compile("examples/hello.elda").
{ok,hello,[]}
2> hello:main().
```

`elda:compile/1` compiles a file and loads the module into the running
shell. Errors point to the exact place in the source:

```
examples/hello.elda:4:28: error: use 'and' instead of ',' in guards
   |
 4 | pub f(X) when is_integer(X), X > 0 -> ok
   |                            ^
```

Requires Erlang/OTP 28.

## Known limitations

- A `case` can't be written on a single line: its clauses must start on
  the following lines.
- A guard split over several lines isn't recognised in the clauses of a
  `try` expression; keep those guards on one line.
- No `-spec`, `-type`, `-include` or user-defined macros yet.
- The old prefix form `catch Expr` isn't supported; use `try`.

## License

See [LICENSE](LICENSE).