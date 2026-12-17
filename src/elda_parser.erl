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
    {program, Module, parse_functions(skip_newlines(Rest), [])}.

parse_functions([], Acc) ->
    lists:reverse(Acc);
parse_functions([{pub, Line} | T], Acc) ->
    parse_functions(T, [{pub} | Acc]);
parse_functions([_ | T], Acc) ->
    parse_functions(T, Acc).


parse(Tokens) ->
    parse_program(Tokens).