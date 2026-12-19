-module(elda_scan).
-export([scan/1]).

-define(TOK_LINE(T), element(1, element(2, T))).

-define(REJECTED, #{'andalso' => "use 'and' instead of 'andalso'",
                    'orelse'  => "use 'or' instead of 'orelse'",
                    'if'      => "'if' is not supported; use case instead",
                    'of' => "'of' is not needed when using case expressions",
                    'div' => "use '//' instead of 'div' for integer division",
                    'rem' => "use '%' instead of 'rem' for remainder "}).

%% Elda keyword -> Erlang keyword
-define(KEYWORDS, #{'and' => 'andalso',
                    'or'  => 'orelse'}).
%% words that erl_scan sees as plain atoms but you want as keywords, e.g. fn -> fun
-define(ATOM_KEYWORDS, #{'fn' => 'fun'}).

%% =================================================
%% Insert the 'of' that Elda leaves out.
%% =================================================
insert_of([]) -> [];
insert_of([{'case', _} = C | T]) ->
    {Expr, Rest} = case_expr(T, 0, []),
    [C | Expr] ++ insert_of(Rest);
insert_of([{'try', _} = Tr | T]) ->
    {Body, Rest} = try_body(T, 0, []),
    [Tr | insert_of(Body)] ++ insert_of(Rest);      % nested case/try inside the body
insert_of([Tok | T]) ->
    [Tok | insert_of(T)].

%% case Expr <newline> clauses...  → insert 'of' at the line break
case_expr([], _D, Acc) ->
    {lists:reverse(Acc), []};
case_expr([{'->', P} | _], 0, _Acc) ->
    error({elda_error, P, "case clauses must start on a new line"});
case_expr([Next | _] = T, 0, [Prev | _] = Acc) when ?TOK_LINE(Next) > ?TOK_LINE(Prev) ->
    {lists:reverse([{'of', element(2, Prev)} | Acc]), T};
case_expr([Tok | T], D, Acc) ->
    case_expr(T, D + depth_change(Tok, T), [Tok | Acc]).

%% try Body <newline> Pattern -> ...   → insert 'of' before the first clause line
%% try Body <newline> catch ...        → no 'of'
try_body([], _D, Acc) ->
    {lists:reverse(Acc), []};
try_body([{Kw, _} | _] = T, 0, Acc) when Kw =:= 'catch'; Kw =:= 'after' ->
    {lists:reverse(Acc), T};
try_body([Next | _] = T, 0, [Prev | _] = Acc) when ?TOK_LINE(Next) > ?TOK_LINE(Prev) ->
    case line_has_arrow(T) of
        true  -> {lists:reverse([{'of', element(2, Next)} | Acc]), T};
        false -> try_body_step(T, 0, Acc)
    end;
try_body(T, D, Acc) ->
    try_body_step(T, D, Acc).

try_body_step([Tok | T], D, Acc) ->
    try_body(T, D + depth_change(Tok, T), [Tok | Acc]).

%% Does the line starting at hd(Toks) contain '->' at depth 0?
line_has_arrow([First | _] = T) -> line_has_arrow(T, ?TOK_LINE(First), 0).

line_has_arrow([], _L, _D) -> false;
line_has_arrow([Tok | _], L, _D) when ?TOK_LINE(Tok) =/= L -> false;
line_has_arrow([{'->', _} | _], _L, 0) -> true;
line_has_arrow([Tok | T], L, D) -> line_has_arrow(T, L, D + depth_change(Tok, T)).

%% Nesting: brackets and blocks that end with 'end'.
depth_change({'fun', _}, [{'(', _} | _])            -> 1;   % fun(...) -> ... end
depth_change({'fun', _}, [{var, _, _}, {'(', _} | _]) -> 1;  % fun Name(...) -> ... end
depth_change({K, _}, _) when K =:= '('; K =:= '['; K =:= '{'; K =:= '<<';
                             K =:= 'case'; K =:= 'receive'; K =:= 'try'; K =:= 'begin' -> 1;
depth_change({K, _}, _) when K =:= ')'; K =:= ']'; K =:= '}'; K =:= '>>'; K =:= 'end' -> -1;
depth_change(_, _) -> 0.

%% =================================================
%%  rename keywords and throw error for rejected stuff
%% =================================================
rename_keywords([{'/', P}, {'/', _} | T]) -> [{'div', P} | rename_keywords(T)];
rename_keywords([Tok | T])                -> [rename(Tok) | rename_keywords(T)];
rename_keywords([])                       -> [].

rename({Kw, P}) when is_map_key(Kw, ?REJECTED) ->
    error({elda_error, P, maps:get(Kw, ?REJECTED)});    % check FIRST
rename({Kw, P}) when is_map_key(Kw, ?KEYWORDS) ->
    {maps:get(Kw, ?KEYWORDS), P};
rename({'?', P}) -> {'rem', P}; % we replace new rem syntax (%) with '?' which so its not considered comment
rename({atom, P, A}) when is_map_key(A, ?ATOM_KEYWORDS) ->
    {maps:get(A, ?ATOM_KEYWORDS), P};
rename(Tok) ->
    Tok.

%% =================================================
% STRIP COMMENTS OUT BEFORE TOKENIZING
%% =================================================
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
strip_line([$? | _], normal, _Acc) -> error({elda_error, 1, "unexpected '?'"}); % todo: make sure this is correct
strip_line([$% | T], normal, Acc) -> strip_line(T, normal, [$? | Acc]);  % % → ?  (same width)
strip_line([C | T], S, Acc) -> strip_line(T, S, [C | Acc]).

%% =================================================
% BUILD MODULE TOKENS FROM THE "module mod_name" SYNTAX
%% =================================================
% build_module([{atom, _Pos, module}, {atom, _Pos2, ModName} | T]) when is_atom(ModName) ->
%     Mod = [{'-',1}, {atom,1,module}, {'(',1}, {atom,1,ModName}, {')',1}, {dot,1}],
%     {Mod, T};
build_module([{atom, Pos, module}, {atom, Pos2, ModName} | T]) ->
    Mod = [{'-',Pos}, {atom,Pos,module}, {'(',Pos2}, {atom,Pos2,ModName}, {')',Pos2}, {dot,Pos2}],
    {Mod, T};
build_module(_) ->
    error(module_not_found).

%% =================================================
%% Build exports and also store pub function locations on map for better debugging later
%% =================================================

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


%% =================================================
%% PUBLIC ENTRY
%% =================================================
scan(Raw) ->
    Src = strip_comments(Raw),
    {ok, Tokens0, _EndLoc} = erl_scan:string(Src, {1,1}),
    Tokens1 = insert_of(rename_keywords(Tokens0)),   % rename FIRST, then insert 'of'
    {ModToks, Tokens2} = build_module(Tokens1),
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
