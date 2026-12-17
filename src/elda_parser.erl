-module(elda_parser).
-export([parse/1]).

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%%
%% https://www.erlang.org/doc/apps/erts/absform.html
%%
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

skip_newlines([{newline, _} | T]) -> skip_newlines(T);
skip_newlines(Tokens)             -> Tokens.

parse_module([{module, Line}, {atom, _Line2, ModuleName} | T]) ->
    {{attribute, Line, module, ModuleName}, T};
parse_module([Token | _]) ->
    error({parse_error, element(2, Token), expected_module}).

parse_program(Tokens) ->
    {Module, Rest} = parse_module(skip_newlines(Tokens)),
    {program, Module, parse_functions(Rest, [])}.

parse_functions([{newline, _} | T], Acc) ->
    parse_functions(T, Acc);
parse_functions([{eof, _}], Acc) ->
    lists:reverse(Acc);
parse_functions([{pub, Line} | T], Acc) ->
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
        [Token | _]    -> error({parse_error, element(2, Token), expected_comma_or_paren})
    end.

parse_expr([{Type, _, _} = Token | T])
    when Type =:= var; Type =:= atom; Type =:= integer; Type =:= float ->
    {Token, T};
parse_expr([Token | _]) ->
    error({parse_error, element(2, Token), expected_expression}).

parse_function([{atom, Line, FunctionName}, {'(', _} | T]) ->
    Args = parse_args(T),
    io:format("Args: ~p~n", [Args]),

    {something, T};
parse_function([H | T]) ->
    {something, T}.



parse(Tokens) ->
    parse_program(Tokens).