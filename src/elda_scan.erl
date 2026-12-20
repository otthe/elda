-module(elda_scan).
-export([scan/1, scan/2, scan/3, needs_more/1]).

-define(BUILTIN_MACROS, ["MODULE", "MODULE_STRING", "FILE", "LINE",
                         "FUNCTION_NAME", "FUNCTION_ARITY", "MACHINE", "OTP_RELEASE"]).

-define(TOK_LINE(T), element(1, element(2, T))).

-define(REJECTED, #{'andalso' => "use 'and' instead of 'andalso'",
                    'orelse'  => "use 'or' instead of 'orelse'",
                    'if'      => "'if' is not supported; use case instead",
                    'of'      => "'of' is not needed; put case clauses on the next line",
                    'div'     => "use '//' instead of 'div' for integer division",
                    'rem'     => "use '%' instead of 'rem' for remainder",
                    '=:=' => "use '==' instead of '=:='",
                    '=/=' => "use '!=' instead of '=/='",
                    '/='  => "use '!=' instead of '/='",
                    '=<'  => "use '<=' instead of '=<'"}).

%% Elda keyword -> Erlang keyword
-define(KEYWORDS, #{'and' => 'andalso',
                    'or'  => 'orelse',
                    '==' => '=:=',
                    '<=' => '=<'}).

%% words that erl_scan sees as plain atoms but you want as keywords, e.g. fn -> fun
% -define(ATOM_KEYWORDS, #{'fn' => 'fun'}).
-define(ATOM_KEYWORDS, #{}).

%% =================================================
%% PUBLIC ENTRY
%% =================================================

scan(Raw) -> scan(Raw, "").

scan(Raw, File) -> scan(Raw, File, []).

%% Opts:
%%   {default_module, Name} - script mode: a file without a 'module' line
%%                            becomes module Name (used by 'elda run file.elda')
scan(Raw, File, Opts) ->
    Src = strip_comments(Raw),
    Tokens0 = case erl_scan:string(Src, {1,1}) of
                  {ok, Toks, _EndLoc} -> Toks;
                  {error, {Pos, Mod, Desc}, _} ->
                      error({elda_error, Pos, lists:flatten(Mod:format_error(Desc))})
              end,
    Tokens1 = reject_records(reject_guard_punct(insert_of(rename_keywords(Tokens0)))),
    {ModToks, Tokens2} = build_module(Tokens1, Opts),
    {atom, _, ModName} = lists:nth(4, ModToks),          % -module ( NAME ) .
    {ExportToks, Tokens3, PubMap} = build_exports(Tokens2),
    Tokens4 = layout(Tokens3),
    Tokens5 = expand_macros(Tokens4, #{module => ModName, file => File}),
    {ok, ModToks ++ ExportToks ++ Tokens5, PubMap}.

% scan(Raw) ->
%     Src = strip_comments(Raw),
%     {ok, Tokens0, _EndLoc} = erl_scan:string(Src, {1,1}),
%     Tokens1 = reject_records(reject_guard_punct(insert_of(rename_keywords(Tokens0)))),   % rename FIRST, then insert 'of'
%     {ModToks, Tokens2} = build_module(Tokens1),
%     {ExportToks, Tokens3, PubMap} = build_exports(Tokens2),
%     Tokens4 = layout(Tokens3),                       % insert , ; . at line breaks
%     {ok, ModToks ++ ExportToks ++ Tokens4, PubMap}.

%% =================================================
%% STRIP COMMENTS OUT BEFORE TOKENIZING
%% =================================================
strip_comments(Src) ->
    Lines = string:split(Src, "\n", all),
    Numbered = lists:zip(lists:seq(1, length(Lines)), Lines),
    lists:flatten(lists:join("\n", [strip_line(L, normal, [], N) || {N, L} <- Numbered])).

%% LineNo is only used for error positions; the column is length(Acc) + 1
%% because Acc holds exactly the characters seen so far on this line.
strip_line([], _, Acc, _N) -> lists:reverse(Acc);
strip_line([$\\, C | T], S, Acc, N) when S =/= normal -> strip_line(T, S, [C, $\\ | Acc], N);
strip_line([$" | T], normal, Acc, N) -> strip_line(T, str,    [$" | Acc], N);
strip_line([$" | T], str,    Acc, N) -> strip_line(T, normal, [$" | Acc], N);
strip_line([$' | T], normal, Acc, N) -> strip_line(T, quote,  [$' | Acc], N);
strip_line([$' | T], quote,  Acc, N) -> strip_line(T, normal, [$' | Acc], N);
strip_line([$$, C | T], normal, Acc, N) -> strip_line(T, normal, [C, $$ | Acc], N);   % $# char literal
% strip_line([$#, ${ | T], normal, Acc, N) -> strip_line(T, normal, [${, $# | Acc], N); % keep maps #{
% strip_line([$# | _], normal, Acc, _N) -> lists:reverse(Acc);                         % comment: drop rest
strip_line([$#, ${ | T], normal, Acc, N) ->
    strip_line(T, normal, [${, $# | Acc], N);                   % map: #{
strip_line([$#], normal, Acc, _N) ->
    lists:reverse(Acc);                                          % lone # at end of line
strip_line([$#, C | _], normal, Acc, _N)
  when C =:= $\s; C =:= $\t; C =:= $#; C =:= $\r ->
    lists:reverse(Acc);                                          % comment: "# ...", "###"
strip_line([$# | T], normal, Acc, N) ->
    strip_line(T, normal, [$# | Acc], N);                        % #person etc: let reject_records report it
%strip_line([$? | _], normal, Acc, N) ->
    %error({elda_error, {N, length(Acc) + 1}, "unexpected '?'"});
strip_line([$? | T], normal, Acc, N) ->
    Name = lists:takewhile(fun is_ident_char/1, T),
    case lists:member(Name, ?BUILTIN_MACROS) of
        true  -> strip_line(T, normal, [$_ | Acc], N);       % ?MODULE -> _MODULE (same width)
        false -> error({elda_error, {N, length(Acc) + 1},
                        "unknown macro '?" ++ Name ++ "'; only built-in macros are supported"})
    end;
strip_line([$% | T], normal, Acc, N) -> strip_line(T, normal, [$? | Acc], N);        % % -> ? (same width)
strip_line([C | T], S, Acc, N) -> strip_line(T, S, [C | Acc], N).

is_ident_char(C) ->
    (C >= $a andalso C =< $z) orelse (C >= $A andalso C =< $Z) orelse
    (C >= $0 andalso C =< $9) orelse C =:= $_.

%% =================================================
%% RENAME KEYWORDS AND THROW ERROR FOR REJECTED STUFF
%% =================================================
rename_keywords([{'/', P}, {'/', _} | T]) -> [{'div', P} | rename_keywords(T)]; % integer division
rename_keywords([{'!', {L, C} = P}, {'=', {L, C2}} | T]) when C2 =:= C + 1 -> %not equal (strict)
    [{'=/=', P} | rename_keywords(T)];
rename_keywords([{'>>', _} = A, {'<=', _} = B | T]) ->
    [A, B | rename_keywords(T)];  % binary generator, not comparison
rename_keywords([Tok | T])                -> [rename(Tok) | rename_keywords(T)];
rename_keywords([])                       -> [].

rename({Kw, P}) when is_map_key(Kw, ?REJECTED) ->
    error({elda_error, P, maps:get(Kw, ?REJECTED)});    % check FIRST
rename({Kw, P}) when is_map_key(Kw, ?KEYWORDS) ->
    {maps:get(Kw, ?KEYWORDS), P};
rename({'?', P}) ->
    {'rem', P};                                         % '%' was turned into '?' in strip_line
rename({atom, P, A}) when is_map_key(A, ?ATOM_KEYWORDS) ->
    {maps:get(A, ?ATOM_KEYWORDS), P};
rename(Tok) ->
    Tok.

%% =================================================
%% REJECT PUNCTUATIONS IN GUARDS
%% =================================================
reject_guard_punct([{'when', _} = W | T]) ->
    [W | guard(T, 0)];
reject_guard_punct([Tok | T]) -> [Tok | reject_guard_punct(T)];
reject_guard_punct([]) -> [].

guard([{'->', _} | _] = T, 0) -> reject_guard_punct(T);
guard([{',', P} | _], 0) -> error({elda_error, P, "use 'and' instead of ',' in guards"});
guard([{';', P} | _], 0) -> error({elda_error, P, "use 'or' instead of ';' in guards"});
guard([Tok | T], D) -> [Tok | guard(T, D + depth_change(Tok, T))];
guard([], _) -> [].

%% =================================================
%% REJECT RECORDS (but keep maps: #{ and M#{ )
%% =================================================
reject_records([{'#', _} = H, {'{', _} = B | T]) ->
    [H, B | reject_records(T)];                         % #{...} or M#{...}: a map, fine
reject_records([{'#', P} | _]) ->
    error({elda_error, P, "records are not supported; use maps instead"});
reject_records([Tok | T]) ->
    [Tok | reject_records(T)];
reject_records([]) ->
    [].

%% =================================================
%% INSERT THE 'of' THAT ELDA LEAVES OUT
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

%% case Expr <newline> clauses...  -> insert 'of' at the line break
case_expr([], _D, Acc) ->
    {lists:reverse(Acc), []};
case_expr([{'->', P} | _], 0, _Acc) ->
    error({elda_error, P, "case clauses must start on a new line"});
case_expr([Next | _] = T, 0, [Prev | _] = Acc) when ?TOK_LINE(Next) > ?TOK_LINE(Prev) ->
    {lists:reverse([{'of', element(2, Prev)} | Acc]), T};
case_expr([Tok | T], D, Acc) ->
    case_expr(T, D + depth_change(Tok, T), [Tok | Acc]).

%% try Body <newline> Pattern -> ...   -> insert 'of' before the first clause line
%% try Body <newline> catch ...        -> no 'of'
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
%% (Single line only; used by try_body. The layout pass uses has_arrow_ahead.)
line_has_arrow([First | _] = T) -> line_has_arrow(T, ?TOK_LINE(First), 0).

line_has_arrow([], _L, _D) -> false;
line_has_arrow([Tok | _], L, _D) when ?TOK_LINE(Tok) =/= L -> false;
line_has_arrow([{'->', _} | _], _L, 0) -> true;
line_has_arrow([Tok | T], L, D) -> line_has_arrow(T, L, D + depth_change(Tok, T)).

%% Nesting: brackets and blocks that end with 'end'.
depth_change({'fun', _}, [{'(', _} | _])              -> 1;   % fun(...) -> ... end
depth_change({'fun', _}, [{var, _, _}, {'(', _} | _]) -> 1;   % fun Name(...) -> ... end
depth_change({K, _}, _) when K =:= '('; K =:= '['; K =:= '{'; K =:= '<<';
                             K =:= 'case'; K =:= 'receive'; K =:= 'try';
                             K =:= 'begin'; K =:= 'maybe' -> 1;
depth_change({K, _}, _) when K =:= ')'; K =:= ']'; K =:= '}'; K =:= '>>'; K =:= 'end' -> -1;
depth_change(_, _) -> 0.

%% =================================================
%% BUILD MODULE + BEHAVIOUR TOKENS FROM THE FILE HEADER
%%   module name
%%   behaviour gen_server      (zero or more, 'behavior' also accepted)
%% =================================================
build_module([{atom, Pos, module}, {atom, Pos2, ModName} | T], _Opts) ->
    Mod = [{'-',Pos}, {atom,Pos,module}, {'(',Pos2}, {atom,Pos2,ModName}, {')',Pos2}, {dot,Pos2}],
    {Behs, T2} = take_behaviours(T, []),
    {Mod ++ Behs, T2};
build_module(Tokens, Opts) ->
    case proplists:get_value(default_module, Opts) of
        undefined ->
            error({elda_error, {1, 1}, "file must start with 'module name'"});
        ModName ->
            %% Script mode: behave as if the file started with 'module ModName'.
            P = {1, 1},
            Mod = [{'-',P}, {atom,P,module}, {'(',P}, {atom,P,ModName}, {')',P}, {dot,P}],
            {Behs, T2} = take_behaviours(Tokens, []),
            {Mod ++ Behs, T2}
    end.

take_behaviours([{atom, P, B}, {atom, P2, Name} | T], Acc)
  when (B =:= behaviour orelse B =:= behavior),
       element(1, P) =:= element(1, P2) ->               % both words on the same line
    Toks = [{'-',P}, {atom,P,behaviour}, {'(',P2}, {atom,P2,Name}, {')',P2}, {dot,P2}],
    take_behaviours(T, Acc ++ Toks);
take_behaviours(T, Acc) ->
    {Acc, T}.

%% =================================================
%% BUILD EXPORTS AND STORE PUB FUNCTION LOCATIONS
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
        [{'fun', _} | _] ->
            error({elda_error, Pos, "funs can't be exported; return the fun from a pub function instead"});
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
  when Kw =:= 'case'; Kw =:= 'receive'; Kw =:= 'try'; Kw =:= 'begin'; Kw =:= 'maybe' ->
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

%% ============================================================
%% LAYOUT: insert ',' ';' '.' at line breaks
%% ============================================================

layout([]) -> [];
layout(Toks) ->
    [First | Rest] = group_lines(Toks),
    Fun0 = case header_name(First, Rest) of {ok, N} -> N; none -> none end,
    Out = layout_lines(Rest, lists:last(First), update_stack(First, []),
                       Fun0, lists:reverse(First)),
    close_last(Out).

layout_lines([], _Prev, _Stack, _Fun, Acc) ->
    lists:reverse(Acc);
layout_lines([Line | Rest], Prev, Stack, Fun, Acc) ->
    {Sep, Fun2} = separator(Prev, Line, Rest, Stack, Fun),
    Acc2 = lists:reverse(Line, Sep ++ Acc),        % Acc is reversed: Sep goes before Line
    layout_lines(Rest, lists:last(Line), update_stack(Line, Stack), Fun2, Acc2).


adjacent_strings({string, _, _}, {string, _, _}) -> true;
adjacent_strings(_, _) -> false.

%% Decide what goes between the previous line and Line.
%% Rest = the lines after Line, used to look ahead over multi-line headers/guards.
separator(Prev, [Next | _] = Line, Rest, Stack, Fun) ->
    P = element(2, Prev),                          % put separator at end of previous line
    Header = case Stack of
                 [] -> header_name(Line, Rest);
                 _  -> none
             end,
    Fun2 = case Header of {ok, Name} -> Name; none -> Fun end,
    Sep = case Stack of
            [bracket | _] ->
                case prev_continues(Prev) orelse next_continues(Next)
                    orelse adjacent_strings(Prev, Next) of
                    true  -> [];
                    false -> error({elda_error, element(2, Prev),
                                    "missing ',' between items"})
                end;
              _ ->
                  Continues = prev_continues(Prev) orelse next_continues(Next),
                  if
                      Continues                          -> [];
                      Stack =:= [], Header =:= {ok, Fun} -> [{';', P}];
                      Stack =:= [], Header =/= none      -> [{dot, P}];
                      Stack =:= []                       -> [{',', P}];
                      true ->
                          case has_arrow_ahead(Line, Rest) of   % multi-line guards in case too
                              true  -> [{';', P}];
                              false -> [{',', P}]
                          end
                  end
          end,
    {Sep, Fun2}.

%% A function clause header: name( ... possibly over several continued lines ... ->
header_name([{atom, P, Name}, {'(', _} | ArgToks] = Line, Rest) ->
    case has_arrow_ahead(Line, Rest) of
        true  -> {ok, {Name, count_args(ArgToks ++ lists:append(Rest), P)}};
        false -> none
    end;
header_name(_, _) -> none.

%% Scan from the start of Line, following continuation lines,
%% for a '->' at depth 0.
has_arrow_ahead(Line, Rest) -> arrow_scan(Line, Rest, 0, none).

arrow_scan(_Toks, _Rest, D, _Prev) when D < 0 ->
    false;                                              % left the enclosing block: not a clause
arrow_scan([{'->', _} | _], _Rest, 0, _Prev) ->
    true;
arrow_scan([Tok | T], Rest, D, _Prev) ->
    arrow_scan(T, Rest, D + depth_change(Tok, T), Tok);
arrow_scan([], [], _D, _Prev) ->
    false;
arrow_scan([], [Line | More], D, Prev) when D > 0 ->      % inside brackets: always continues
    arrow_scan(Line, More, D, Prev);
arrow_scan([], [[Next | _] = Line | More], 0, Prev) ->
    case prev_continues(Prev) orelse next_continues(Next) of
        true  -> arrow_scan(Line, More, 0, Prev);
        false -> false                                    % expression ended, no '->'
    end.

%% Track what we're inside: brackets vs blocks that end with 'end'.
update_stack([], S) -> S;
update_stack([{'fun', _} | [{'(', _} | _] = T], S)              -> update_stack(T, [block | S]);
update_stack([{'fun', _} | [{var, _, _}, {'(', _} | _] = T], S) -> update_stack(T, [block | S]);
update_stack([{K, _} | T], S)
  when K =:= 'case'; K =:= 'receive'; K =:= 'try'; K =:= 'begin'; K =:= 'maybe' ->
    update_stack(T, [block | S]);
update_stack([{K, _} | T], S)
  when K =:= '('; K =:= '['; K =:= '{'; K =:= '<<' ->
    update_stack(T, [bracket | S]);
update_stack([{K, _} | T], [_ | S])
  when K =:= ')'; K =:= ']'; K =:= '}'; K =:= '>>'; K =:= 'end' ->
    update_stack(T, S);
update_stack([_ | T], S) ->
    update_stack(T, S).

%% Previous line ends with something that needs more.
prev_continues(Tok) ->
    lists:member(element(1, Tok),
      [',', ';', dot, '->', '(', '[', '{', '<<', '|', '||', '<-', '<=', '=', '!',
       ':', '::', '#', '=>', ':=', '?=',
       'when', 'of', 'case', 'receive', 'try', 'begin', 'catch', 'after', 'fun',
       'maybe', 'else', 'andalso', 'orelse', 'xor', 'not', 'bnot',
       '+', '-', '*', '/', 'div', 'rem', 'band', 'bor', 'bxor', 'bsl', 'bsr',
       '++', '--', '==', '/=', '=<', '<', '>=', '>', '=:=', '=/=']).

%% Next line starts with something that can't begin an expression.
%% '-', '+', 'not', 'bnot' are NOT here: at line start they're unary -> new expression.
next_continues(Tok) ->
    lists:member(element(1, Tok),
      [')', ']', '}', '>>', ',', ';', dot, '->', '|', '||', '<-', '<=', '=', '!',
       ':', '::', '=>', ':=',
       'when', 'of', 'end', 'catch', 'after', 'else', 'andalso', 'orelse', 'xor',
       '*', '/', 'div', 'rem', 'band', 'bor', 'bxor', 'bsl', 'bsr',
       '++', '--', '==', '/=', '=<', '<', '>=', '>', '=:=', '=/=']).

group_lines([]) -> [];
group_lines([T | _] = Toks) ->
    L = ?TOK_LINE(T),
    {Same, Rest} = lists:splitwith(fun(X) -> ?TOK_LINE(X) =:= L end, Toks),
    [Same | group_lines(Rest)].

close_last(Toks) ->
    case lists:last(Toks) of
        {dot, _} -> Toks;
        Last     -> Toks ++ [{dot, element(2, Last)}]
    end.

%% =================================================
%% EXPAND BUILT-IN MACROS
%% =================================================
%% Ctx = #{module := atom(), file := string()}
%% Fun = start (at the beginning of a form) | {Name, Arity}
expand_macros(Toks, Ctx) -> expand_macros(Toks, Ctx, start).

expand_macros([], _Ctx, _Fun) ->
    [];
expand_macros([{atom, P, Name}, {'(', _} | Args] = Toks, Ctx, start) ->
    expand_macros(Toks, Ctx, {Name, count_args(Args, P)});   % header of a new function
expand_macros([{dot, _} = D | T], Ctx, _Fun) ->
    [D | expand_macros(T, Ctx, start)];
expand_macros([{var, P, V} = Tok | T], Ctx, Fun) ->
    case macro_value(V, P, Ctx, Fun) of
        none -> [Tok | expand_macros(T, Ctx, Fun)];
        New  -> [New | expand_macros(T, Ctx, Fun)]
    end;
expand_macros([Tok | T], Ctx, Fun) ->
    [Tok | expand_macros(T, Ctx, Fun)].

macro_value('_MODULE', P, #{module := M}, _)        -> {atom, P, M};
macro_value('_MODULE_STRING', P, #{module := M}, _) -> {string, P, atom_to_list(M)};
macro_value('_FILE', P, #{file := F}, _)            -> {string, P, F};
macro_value('_LINE', {L, _} = P, _, _)              -> {integer, P, L};
macro_value('_FUNCTION_NAME', P, _, {N, _})         -> {atom, P, N};
macro_value('_FUNCTION_ARITY', P, _, {_, A})        -> {integer, P, A};
macro_value('_MACHINE', P, _, _)                    -> {atom, P, 'BEAM'};
macro_value('_OTP_RELEASE', P, _, _)                ->
    {integer, P, list_to_integer(erlang:system_info(otp_release))};
macro_value(_, _, _, _)                             -> none.
%% =================================================
%% FOR THE SHELL: is the input unfinished?
%% True when a bracket or block is still open, the last line ends with an
%% operator, or a string is open. Used by 'elda repl' to keep reading lines.
%% =================================================
needs_more(Src) ->
    try erl_scan:string(strip_comments(Src), {1, 1}) of
        {ok, [], _} ->
            false;
        {ok, Toks, _} ->
            open_depth(Toks, 0) > 0 orelse prev_continues(lists:last(Toks));
        {error, {_, erl_scan, Desc}, _} ->
            %% An unterminated string or quoted atom means "keep reading".
            %% The error term differs between OTP versions, but the message
            %% always starts with "unterminated".
            Msg = lists:flatten(erl_scan:format_error(Desc)),
            string:prefix(Msg, "unterminated") =/= nomatch;
        {error, _, _} ->
            false                                % let the evaluator report it
    catch
        error:{elda_error, _, _} -> false        % e.g. unknown macro
    end.

open_depth([], D) -> D;
open_depth([T | Rest], D) -> open_depth(Rest, D + depth_change(T, Rest)).
