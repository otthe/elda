-module(elda_parser).
-export([parse/1]).

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%%
%% https://www.erlang.org/doc/apps/erts/absform.html
%%
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

line(Token) ->
    element(2, Token).

make_list(Line, Items) ->
    lists:foldr(fun(Item, Tail) -> {cons, Line, Item, Tail} end,
                {nil, Line}, Items).

expect(Type, [{Type, _Line} | T]) ->
    T;
expect(Type, [Token | _]) ->
    error({parse_error, line(Token), {expected, Type, got, element(1, Token)}}).

skip_newlines([{newline, _} | T]) -> skip_newlines(T);
skip_newlines(Tokens)             -> Tokens.

build_exports(Functions) ->
    build_exports(Functions, []).

build_exports([], Acc) ->
    lists:reverse(Acc);
build_exports([{pub, {function, Line, Name, Arity, _}} | T], Acc) ->
    build_exports(T, [{attribute, Line, export, [{Name, Arity}]} | Acc]);
build_exports([{private, _} | T], Acc) ->
    build_exports(T, Acc).

build_body(Functions) ->
    build_body(Functions, []).

build_body([], Acc) ->
    lists:reverse(Acc);
build_body([{_, {function, Line, Name, Arity, _}=Function} | T], Acc) ->
    build_body(T, [Function | Acc]);
build_body([H | T], Acc) ->
    error(unrecognized_function).

parse_program(Tokens) ->
    {Module, Rest} = parse_module(skip_newlines(Tokens)),
    Body = parse_functions(Rest, []),
    [Module | build_exports(Body) ++ build_body(Body)].

parse_module([{module, Line}, {atom, _Line2, ModuleName} | T]) ->
    {{attribute, Line, module, ModuleName}, T};
parse_module([Token | _]) ->
    error({parse_error, element(2, Token), expected_module}).

parse_functions([{newline, _} | T], Acc) ->
    parse_functions(T, Acc);
parse_functions([{eof, _}], Acc) ->
    lists:reverse(Acc);
parse_functions([{pub, _Line} | T], Acc) ->
    {Form, Rest} = parse_function(T),
    parse_functions(Rest, [{pub, Form} | Acc]);
parse_functions(Tokens, Acc) ->
    {Form, Rest} = parse_function(Tokens),
    parse_functions(Rest, [{private, Form} | Acc]).

parse_args(Tokens) ->
    case skip_newlines(Tokens) of
        [{')', _} | T] -> {[], T};
        Rest           -> parse_args(Rest, [])
    end.

parse_args(Tokens, Acc) ->
    {Arg, Rest} = parse_expr(skip_newlines(Tokens)),
    case skip_newlines(Rest) of
        [{',', _} | T] -> parse_args(T, [Arg | Acc]);
        [{')', _} | T] -> {lists:reverse([Arg | Acc]), T};
        [Token | _]    -> error({parse_error, line(Token), expected_comma_or_paren})
    end.


parse_expr([{string, Line, Items} | T]) ->
    {{string, Line, Items}, T};
parse_expr([{Type, _, _} = Token | T])
    when Type =:= var; Type =:= atom; Type =:= integer; Type =:= float ->
    {Token, T};
parse_expr([{'{', Line} | T]) ->
    {Items, Rest} = parse_sequence('}', T),
    {{tuple, Line, Items}, Rest};
parse_expr([{'[', Line} | T]) ->
    {Items, Rest} = parse_sequence(']', T),
    {make_list(Line, Items), Rest};
parse_expr([Token | _]) ->
    error({parse_error, line(Token), expected_expression}).

parse_sequence(Close, Tokens) ->
    case skip_newlines(Tokens) of
        [{Close, _} | T] -> {[], T};
        Rest             -> parse_sequence(Close, Rest, [])
    end.
    
parse_sequence(Close, Tokens, Acc) ->
    {Item, Rest} = parse_expr(skip_newlines(Tokens)),
    case skip_newlines(Rest) of
        [{',', _} | T]   -> parse_sequence(Close, T, [Item | Acc]);
        [{Close, _} | T] -> {lists:reverse([Item | Acc]), T};
        [Token | _]      -> error({parse_error, element(2, Token), {expected, ',', 'or', Close}})
    end.

parse_function([{atom, Line, FunctionName}, {'(', _} | T]) ->
    {Args, Rest1} = parse_args(T),
    Rest2 = expect('->', Rest1),
    {Body, Rest3} = parse_expr(skip_newlines(Rest2)),
    Rest4 = expect('.', Rest3),
    Clause = {clause, Line, Args, [], [Body]},
    {{function, Line, FunctionName, length(Args), [Clause]}, Rest4};
parse_function([H | T]) ->
    {something, T}.

parse(Tokens) ->
    parse_program(Tokens).