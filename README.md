# Elda - Erlang for everyone!

Elda is a language front-end to the Erlang compiler: the essence of Erlang,
with a more approachable syntax and a developer-friendly toolchain. Elda and
Erlang code can call each other freely and use all of OTP.

> **Status: experiment.** The language may still change between releases.
> Feedback is very welcome.

**Documentation: [otthe.github.io/elda](https://otthe.github.io/elda)**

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

pub describe(Shape) ->
    A = area(Shape)
    Size = case A <= 10
        true -> small
        false -> large
    end
    print("~p has area ~p (~p)", [Shape, A, Size])
    {?MODULE, Size}
```

See the [language guide](https://otthe.github.io/elda/guide.html) for the
rules, or [Elda for Erlang programmers](https://otthe.github.io/elda/erlang.html)
for a side-by-side comparison.

## Install

Requires Erlang/OTP 25 or newer and [rebar3](https://rebar3.org).

```sh
git clone https://github.com/otthe/elda
cd elda
rebar3 escriptize
cp _build/default/bin/elda ~/.local/bin/     # or anywhere on your PATH
```

## Quick start

Run a single file, with no project needed:

```elixir
# hello.elda
main() ->
    Name = input("What's your name? ")
    print("Hello, ~ts!", [Name])
```

```sh
elda run hello.elda
```

Or create a project:

```sh
elda new my_app
cd my_app
elda run          # build, then call main() in src/my_app.elda
elda test         # run the tests in test/
elda shell        # interactive shell; your code reloads when you save
```

More in the [tools documentation](https://otthe.github.io/elda/tools.html).

## Editor support

To install Elda syntax highlighting for VSCode, build the extension package at `editors/vscode/` and install it with VS Code
(requires Node.js for `npx`):

```sh
cd editors/vscode
npx @vscode/vsce package
code --install-extension elda-0.1.0.vsix
```

Or in VS Code: open the Extensions view, choose *Install from VSIX...* in the
`...` menu, and pick the `.vsix` file.

## In this repository

- `src/`: the compiler, the `elda` command and the runtime library
- `editors/vscode/`: the Visual Studio Code extension (see above)

For projects with dependencies or releases, the
[rebar3_elda](https://github.com/otthe/rebar3_elda) plugin compiles `.elda`
files as part of a normal rebar3 build.

## License

See [LICENSE.md](LICENSE.md).
