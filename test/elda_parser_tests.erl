-module(elda_parser_tests).
-include_lib("eunit/include/eunit.hrl").

%% Helpers. Their names don't end in _test, so eunit doesn't run them.

parse(Source) ->
    {ok, Tokens} = elda_lexer:scan(Source),
    elda_parser:parse(Tokens).

%% Puts an expression in a small function and returns only its form.
%% The expression is always on line 2.
parse_expr(Source) ->
    [_Module, _Export, Function] =
        parse("module m\npub f() -> " ++ Source ++ "."),
    {function, _, f, 0, [{clause, _, [], [], [Expr]}]} = Function,
    Expr.

%% Compiles and loads a program, so its functions can be called.
load(Source) ->
    {ok, Module, Binary} = compile:forms(parse(Source)),
    {module, Module} = code:load_binary(Module, "test.elda", Binary),
    Module.

%% One expression at a time.

atom_test() ->
    ?assertEqual({atom, 2, ok}, parse_expr("ok")).

empty_tuple_test() ->
    ?assertEqual({tuple, 2, []}, parse_expr("{}")).

list_test() ->
    ?assertEqual({cons, 2, {integer, 2, 1},
                  {cons, 2, {integer, 2, 2}, {nil, 2}}},
                 parse_expr("[1, 2]")).

nested_test() ->
    ?assertEqual({tuple, 2, [{atom, 2, a}, {tuple, 2, [{atom, 2, b}]}]},
                 parse_expr("{a, {b}}")).

newlines_inside_brackets_test() ->
    ?assertMatch({tuple, _, [{atom, _, a}, {atom, _, b}]},
                 parse_expr("{\n  a,\n  b\n}")).

%% Whole programs.

only_pub_functions_are_exported_test() ->
    ?assertMatch([{attribute, 1, module, m},
                  {attribute, _, export, [{a, 0}]},
                  {function, 2, a, 0, _},
                  {function, 3, b, 1, _}],
                 parse("module m\npub a() -> ok.\nb(X) -> X.")).

%% Broken code must fail. `_` means "any value here".

missing_comma_test() ->
    ?assertError({parse_error, 2, _},
                 parse("module m\npub f(A B) -> A.")).

missing_module_test() ->
    ?assertError({parse_error, 1, expected_module},
                 parse("pub f() -> ok.")).

missing_dot_test() ->
    ?assertError({parse_error, 2, _},
                 parse("module m\npub f() -> ok")).

%% End to end: compile Elda code and run it.

compile_and_run_test() ->
    Module = load("module elda_test_tmp\n"
                  "pub main(X) ->\n"
                  "  {ok, [1, \"hi\"], X}."),
    ?assertEqual({ok, [1, <<"hi">>], 5}, Module:main(5)).