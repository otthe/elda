-module(elda_lexer).
-export([scan/1]).

% -define(IS_LOWER(C), (C >= $a andalso C =< $z)).
% -define(IS_UPPER(C), (C >= $A andalso C =< $Z)).
% -define(IS_DIGIT(C), (C >= $0 andalso C =< $9)).

% is_alpha(C) when C >= $a, C =< $z -> true;
% is_alpha(C) when C >= $A, C =< $Z -> true;
% is_alpha(_) -> false.

% Remember to quote words that are also Erlang keywords, such as 'case', 'end' and 'fun', 
% because tokenizer is itself written in Erlang.
is_keyword('module') -> true;
is_keyword('pub') -> true;
is_keyword('case') -> true;
is_keyword(_) -> false.

% print(Val) ->
%     io:format("~p~n", [Val]).

% is_whitespace($\s) -> true;
% is_whitespace(_) -> false.

% is_newline($\n) -> true;
% is_newline(_) -> false.

consume_identifier(Input) ->
    consume_identifier(Input, []).

consume_identifier([Char | Rest], Acc)
    when (Char >= $a andalso Char =< $z);
         (Char >= $A andalso Char =< $Z);
         (Char >= $0 andalso Char =< $9);
         Char =:= $_ ->
    consume_identifier(Rest, [Char | Acc]);

consume_identifier(Rest, Acc) ->
    {lists:reverse(Acc), Rest}.

consume_number(Input) ->
    consume_integer(Input, []).

consume_integer([C | T], Acc) when C >= $0, C =< $9 ->
    consume_integer(T, [C | Acc]);
consume_integer([$., X | T], Acc) when X >= $0, X =< $9 ->
    consume_fraction(T, [X, $. | Acc]);
consume_integer(Rest, Acc) ->
    {{integer, list_to_integer(lists:reverse(Acc))}, Rest}.

consume_fraction([C | T], Acc) when C >= $0, C =< $9 ->
    consume_fraction(T, [C | Acc]);
consume_fraction(Rest, Acc) ->
    {{float, list_to_float(lists:reverse(Acc))}, Rest}.

consume_string(Input) ->
    consume_string(Input, []).

consume_string([$' | T], Acc) ->
    {{atom, list_to_atom(lists:reverse(Acc))}, T};
consume_string([$" | T], Acc) ->
    {{string, lists:reverse(Acc)}, T};
consume_string([$\n | _] = Rest, _Acc) ->
    {{error, unterminated_string}, Rest};
consume_string([], _Acc) ->
    {{error, unterminated_string}, []};
consume_string([C | T], Acc) ->
    consume_string(T, [C | Acc]).

consume_line_comment([$\n | _] = Rest) -> {empty, Rest};
consume_line_comment([])               -> {empty, []};
consume_line_comment([_ | T])          -> consume_line_comment(T).

% consume_block_comment([$*, $/ | T], N) -> {{skip, N}, T};
% consume_block_comment([$\n | T], N)    -> consume_block_comment(T, N + 1);
% consume_block_comment([], _N)          -> {{error, unterminated_comment}, []};
% consume_block_comment([_ | T], N)      -> consume_block_comment(T, N).

tokenize([C | T]) when C =:= $\s ->
    {empty, T};
tokenize([C | T]) when C =:= $\n ->
    {newline, T};
tokenize([C | _]=Chars) when C >= $0, C =< $9 ->
    consume_number(Chars);
tokenize([C | _]=Chars) when C >= $A, C =< $Z ->
    {Token, Rest} = consume_identifier(Chars),
    {{var, list_to_atom(Token)}, Rest};
%% _ ditched vars 
%% todo: maybe this doesnt need separate clause
tokenize([$_ | T]=Chars) ->
    {Token, Rest} = consume_identifier(Chars),
    {{var, list_to_atom(Token)}, Rest};
tokenize([C | T]=Chars) when C >= $a, C =< $z ->
    {Name, Rest} = consume_identifier(Chars),
    Atom = list_to_atom(Name),
    Token = case is_keyword(Atom) of
        true -> Atom;
        false -> {atom, Atom}    
    end,
    {Token, Rest};
tokenize([$" | T]) ->
    consume_string(T);
tokenize([$' | T]) ->
    consume_string(T);
% tokenize([C | T]) when C =:= $( orelse C =:= $) ->
tokenize([$( | T]) -> {'(', T};
tokenize([$) | T]) -> {')', T};
tokenize([${ | T]) -> {'{', T};
tokenize([$} | T]) -> {'}', T};
tokenize([$[ | T]) -> {'[', T};
tokenize([$] | T]) -> {']', T};
tokenize([$, | T]) -> {',', T};
tokenize([$. | T]) -> {'.', T};
%todo: tokenize 'asdasd' as atom (wrapped)
tokenize([$# | T]) -> 
    consume_line_comment(T);
% tokenize([$/, $* | T]) ->
%     consume_block_comment(T, 0); 
tokenize([$-, $> | T]) ->
    {'->', T}; 
tokenize([C | _] = Rest) -> {{error, {unexpected_char, C}}, Rest}.
    %erlang:error(syntax_error).
    %{empty, T}.

scan(List) ->
    scan(List, [], 1).
scan([], Tokens, Line) ->
    {ok, lists:reverse([{eof, Line} | Tokens])};
scan([Char | T], Tokens, Line) ->
    {Token, NewTail} = tokenize([Char | T]),
    case Token of
        empty           -> scan(NewTail, Tokens, Line);
        newline         -> scan(NewTail, [{newline, Line} | Tokens], Line+1);
        {skip, N}       -> scan(NewTail, Tokens, Line + N);
        {error, Reason} -> {error, {Line, Reason}};
        {Type, Value}   -> scan(NewTail, [{Type, Line, Value} | Tokens], Line);
        Type            -> scan(NewTail, [{Type, Line} | Tokens], Line)
        % _ -> scan(NewTail, [Token | Tokens], Line)
    end.