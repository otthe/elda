-module(elda_parser).
-export([parse/1]).

parse_module([{module, Line}, {atom, _Line2, ModuleName} | T]) ->
    {{attribute, Line, module, ModuleName}, T}.

parse_program(Tokens) ->
    {Module, Rest} = parse_module(Tokens),
    {program, Module, Rest}.

parse(Tokens) ->
    parse_program(Tokens).