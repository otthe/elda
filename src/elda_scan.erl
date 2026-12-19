-module(elda_scan).
-export([scan/1]).

% STRIP COMMENTS OUT BEFORE TOKENIZING
strip_comments(Src) ->
    Lines = string:split(Src, "\n", all),
    lists:flatten(lists:join("\n", [strip_line(L, normal, []) || L <- Lines])).

strip_line([], _, Acc) -> lists:reverse(Acc);
strip_line([$\\, C | T], S, Acc) when S =/= normal -> strip_line(T, S, [C, $\\ | Acc]);
strip_line([$" | T], normal, Acc) -> strip_line(T, str,    [$" | Acc]);
strip_line([$" | T], str,    Acc) -> strip_line(T, normal, [$" | Acc]);
strip_line([$' | T], normal, Acc) -> strip_line(T, quote,  [$' | Acc]);
strip_line([$' | T], quote,  Acc) -> strip_line(T, normal, [$' | Acc]);
strip_line([$$, C | T], normal, Acc) -> strip_line(T, normal, [C, $$ | Acc]); % $# char literal
strip_line([$#, ${ | T], normal, Acc) -> strip_line(T, normal, [${, $# | Acc]); % keep maps #{
strip_line([$# | _], normal, Acc) -> lists:reverse(Acc);                       % comment: drop rest
strip_line([C | T], S, Acc) -> strip_line(T, S, [C | Acc]).

% BUILD MODULE TOKENS FROM THE "module mod_name" SYNTAX
build_module([{atom, _Pos, module}, {atom, _Pos2, ModName} | T]) when is_atom(ModName) ->
    Mod = [{'-',1}, {atom,1,module}, {'(',1}, {atom,1,ModName}, {')',1}, {dot,1}],
    {Mod, T};
build_module(_) ->
    error(module_not_found).

%% Returns {ExportTokens, TokensWithoutPub, PubMap}
%%   PubMap :: #{ {Name, Arity} => {Line, Col} }   (position of the `pub` keyword)
build_exports(Tokens) ->
    {Rest, Pubs} = collect_pubs(Tokens, 0, [], []),
    %% Dedupe while keeping source order; first `pub` wins.
    {Entries, PubMap} =
        lists:foldl(
          fun({N, A, Pos}, {Es, M}) ->
                  case maps:is_key({N, A}, M) of
                      true  -> {Es, M};
                      false -> {[{N, A, Pos} | Es], M#{{N, A} => Pos}}
                  end
          end, {[], #{}}, Pubs),
    {export_tokens(lists:reverse(Entries)), Rest, PubMap}.

%% Walk the tokens, drop `pub`, record {Name, Arity, Pos} for each one.
%% Depth = block nesting (case/receive/try/begin/fun ... end).
collect_pubs([], _Depth, Acc, Pubs) ->
    {lists:reverse(Acc), lists:reverse(Pubs)};
collect_pubs([{atom, Pos, pub} | T], Depth, Acc, Pubs) ->
    case T of
        [{atom, _, Name}, {'(', _} | ArgToks] when Depth =:= 0 ->
            Arity = count_args(ArgToks, Pos),
            collect_pubs(T, Depth, Acc, [{Name, Arity, Pos} | Pubs]);   % pub dropped
        [{atom, _, _}, {'(', _} | _] ->
            error({elda_error, Pos, "pub is only allowed on top-level functions"});
        _ ->
            error({elda_error, Pos, "pub must be followed by a function definition"})
    end;
%% anonymous fun:  fun(...) -> ... end
collect_pubs([{'fun', _} = F, {'(', _} = P | T], Depth, Acc, Pubs) ->
    collect_pubs(T, Depth + 1, [P, F | Acc], Pubs);
%% named fun:  fun Fact(...) -> ... end   (fun Mod:f/1 has no end, so require '(')
collect_pubs([{'fun', _} = F, {var, _, _} = V, {'(', _} = P | T], Depth, Acc, Pubs) ->
    collect_pubs(T, Depth + 1, [P, V, F | Acc], Pubs);
collect_pubs([{Kw, _} = Tok | T], Depth, Acc, Pubs)
  when Kw =:= 'case'; Kw =:= 'receive'; Kw =:= 'try'; Kw =:= 'begin' ->
    collect_pubs(T, Depth + 1, [Tok | Acc], Pubs);
collect_pubs([{'end', _} = Tok | T], Depth, Acc, Pubs) ->
    collect_pubs(T, Depth - 1, [Tok | Acc], Pubs);
collect_pubs([Tok | T], Depth, Acc, Pubs) ->
    collect_pubs(T, Depth, [Tok | Acc], Pubs).

%% Tokens start right after the '(' of the function head.
%% Count top-level commas in the argument list.
count_args([{')', _} | _], _Pos) -> 0;
count_args(Toks, Pos) -> count_args(Toks, 0, 1, Pos).

count_args([], _D, _N, Pos) ->
    error({elda_error, Pos, "unclosed argument list"});
count_args([{')', _} | _], 0, N, _Pos) -> N;
count_args([{',', _} | T], 0, N, Pos) -> count_args(T, 0, N + 1, Pos);
count_args([{Open, _} | T], D, N, Pos)
  when Open =:= '('; Open =:= '['; Open =:= '{'; Open =:= '<<' ->
    count_args(T, D + 1, N, Pos);
count_args([{Close, _} | T], D, N, Pos)
  when Close =:= ')'; Close =:= ']'; Close =:= '}'; Close =:= '>>' ->
    count_args(T, D - 1, N, Pos);
count_args([_ | T], D, N, Pos) -> count_args(T, D, N, Pos).

%% -export([name/arity, ...]).
export_tokens([]) ->
    P = {1, 1},
    [{'-',P}, {atom,P,export}, {'(',P}, {'[',P}, {']',P}, {')',P}, {dot,P}];
export_tokens([{_, _, P0} | _] = Entries) ->
    Items = [[{atom,P,N}, {'/',P}, {integer,P,A}] || {N, A, P} <- Entries],
    Body  = lists:append(lists:join([{',', P0}], Items)),
    [{'-',P0}, {atom,P0,export}, {'(',P0}, {'[',P0}] ++ Body ++ [{']',P0}, {')',P0}, {dot,P0}].

scan(Raw) ->
    Src = strip_comments(Raw),
    {ok, Tokens, _EndLoc} = erl_scan:string(Src, {1,1}),
    {ModToks, Tokens2} = build_module(Tokens),
    {ExportToks, Tokens3, PubMap} = build_exports(Tokens2),
    {ok, ModToks ++ ExportToks ++ Tokens3, PubMap}.

% read_erl_file(FileName) ->
%     {ok, Bin} = file:read_file(FileName),
%     io:format("========ERLANG================~n", []),
%     Src = erl_scan:string(unicode:characters_to_list(Bin), {1,1}),
%     io:format("~p~n", [Src]).

% scan(Path) ->
%     case file:read_file(Path) of
%         {ok, Bin} ->
%             Src = strip_comments(unicode:characters_to_list(Bin)),
%             read_erl_file("test/mod_sub.erl"),
%             io:format("========ELDA================~n", []),
%         {ok, Tokens, _EndLoc} = erl_scan:string(Src, {1,1}),
%         {ModToks, Tokens2} = build_module(Tokens),
%         {ExportToks, Tokens3, PubMap} = build_exports(Tokens2),
%         {ok, ModToks ++ ExportToks ++ Tokens3, PubMap};
%         {error, Reason} ->
%             {error, {Path, file:format_error(Reason)}}
%     end.
