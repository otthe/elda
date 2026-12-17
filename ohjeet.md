The trick is to build it backwards: get the compiler's output working first, then write the parts that produce it. You'll have something running on day one. I'll use .earl as a placeholder.

1. Compile a hand-written tree. Paste this into erl:

erlang
Forms = [
  {attribute, 1, module, hello},
  {attribute, 1, export, [{add, 2}]},
  {function, 1, add, 2,
    [{clause, 1, [{var,1,'A'}, {var,1,'B'}], [],
      [{op, 1, '+', {var,1,'A'}, {var,1,'B'}}]}]}
].
{ok, Mod, Bin} = compile:forms(Forms).
code:load_binary(Mod, "hello.earl", Bin).
hello:add(2, 3).   % 5

That's the back half of your compiler. Everything else is about producing Forms from text.

2. Learn to look up any form. When you don't know what the tree should look like, ask Erlang:

erlang
{ok, T, _} = erl_scan:string("add(A, B) -> A + B.").
erl_parse:parse_form(T).

3. Write the lexer (earl_lexer.erl). Aim for just enough to read this file:

erlang
module hello

pub add(A, B) -> A + B.

It should produce tokens such as {pub, 3}, {atom, 3, add}, {'(', 3}, {var, 3, 'A'}, where 3 is the line number.

4. Write the parser (earl_parser.erl). Turn those tokens into the forms from step 1. Your language is so close to Erlang that you can output Erlang forms directly at first, without a tree of your own.

5. Connect the pieces (earl.erl). One function reads the file, then runs the lexer, the parser and compile:forms, and writes hello.beam. You now have a working compiler for a tiny language.

6. Add features one at a time, with a small test program for each:

numbers, atoms, operators and function calls
tuples, lists and strings
multiple function clauses and guards
newlines between expressions
case
fun, ! and receive

After the last one, the counter example should run.

7. Add your own rules. This is where ^X, the reuse error and friendlier messages go. You'll probably want your own tree here, with a separate step that translates it to Erlang forms.

8. Make it usable with a command-line tool, a rebar3 plugin and syntax highlighting.

Steps 3 and 4 are the real learning curve, and the calculator exercise is practice for exactly those. Try step 1 now, since it only takes a couple of minutes. Once you see 5, we can write the lexer together.