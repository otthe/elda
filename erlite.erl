-module(erlite).
-compile(export_all).

-define(IS_LOWER(C), (C >= $a andalso C =< $z)).
-define(IS_UPPER(C), (C >= $A andalso C =< $Z)).
-define(IS_DIGIT(C), (C >= $0 andalso C =< $9)).

is_alpha(C) when C >= $a, C =< $z -> true;
is_alpha(C) when C >= $A, C =< $Z -> true;
is_alpha(_) -> false.

% Remember to quote words that are also Erlang keywords, such as 'case', 'end' and 'fun', 
% because tokenizer is itself written in Erlang.
is_keyword("module") -> true;
is_keyword("pub") -> true;
is_keyword(_) -> false.

readfile(FileName) ->
    {ok, Bin} = file:read_file(FileName).

print(Val) ->
    io:format("~p~n", [Val]).

is_whitespace($\s) -> true;
is_whitespace(_) -> false.

is_newline($\n) -> true;
is_newline(_) -> false.

% consume_atom([], Pos, Token) ->
%     {lists:reverse(Token), Pos};
% consume_atom([C | T], Pos, Token) ->
%     case is_keyword(Token) of
%         true -> 
%             print("keyword"),
%             print(Token),
%             {lists:reverse(Token), Pos};
%         _ -> consume_atom(T, Pos+1, [C | Token])
%     end.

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

tokenize([C | T]) when C =:= $\s ->
    {empty, T};
tokenize([C | T]) when C >= $0, C =< $9 ->
    {empty, T};
tokenize([C | T]=Chars) when C >= $a, C =< $z ->
    consume_identifier(Chars);
tokenize([_ | T]) ->
    {empty, T}.

scan(List) ->
    scan(List, []).
scan([], Tokens) ->
    lists:reverse(Tokens);
scan([Char | T], Tokens) ->
    {Token, NewTail} = tokenize([Char | T]),
    print(Tokens),
    case Token of
        empty -> scan(NewTail, Tokens);
        _ -> scan(NewTail, [Token | Tokens])
    end.

%lexer!
lex(List) ->
    Tokens = scan(List).

test() ->
    {ok, Bin} = readfile("tests/mod_sub.erlt"),
    lex(unicode:characters_to_list(Bin)).