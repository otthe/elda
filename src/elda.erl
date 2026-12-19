-module(elda).
-export([compile/1, compile/2, compile_string/2]).

%% =================================================
%% PUBLIC API
%% =================================================

%% compile(Path) -> {ok, Mod, Warnings} | {error, Errors}
%%   Compiles an .elda file, loads the module into the running VM
%%   and prints errors/warnings.
%%   Errors/Warnings :: [{Pos, Message}]   Pos = {Line, Col} | Line | none
compile(Path) ->
    compile(Path, [report]).

%% Options:
%%   report  - print errors and warnings (leave it out in tests)
compile(Path, Opts) ->
    Result = case file:read_file(Path) of
                 {ok, Bin} ->
                     compile_string(unicode:characters_to_list(Bin), Path);
                 {error, Reason} ->
                     {error, [{none, file:format_error(Reason)}]}
             end,
    case lists:member(report, Opts) of
        true  -> report(Path, Result);
        false -> ok
    end,
    Result.

%% Compile Elda source held in a string. Path is only used in messages.
compile_string(Src, Path) ->
    try
        {ok, Tokens, _PubMap} = elda_scan:scan(Src),
        Forms = parse_forms(split_forms(Tokens)),
        compile_forms(Forms, Path)
    catch
        error:{elda_error, Pos, Msg} ->
            {error, [{Pos, Msg}]}
    end.

%% =================================================
%% TOKENS -> FORMS
%% =================================================

%% Split the token list into one chunk per form, at each dot.
split_forms(Toks) -> split_forms(Toks, [], []).

split_forms([], [], Forms) ->
    lists:reverse(Forms);
split_forms([], [Last | _], _Forms) ->
    error({elda_error, element(2, Last), "missing '.' at end of function"});
split_forms([{dot, _} = D | T], Cur, Forms) ->
    split_forms(T, [], [lists:reverse([D | Cur]) | Forms]);
split_forms([Tok | T], Cur, Forms) ->
    split_forms(T, [Tok | Cur], Forms).

%% Parse each chunk with the standard Erlang parser.
parse_forms(Chunks) -> [parse_form(C) || C <- Chunks].

parse_form(Toks) ->
    case erl_parse:parse_form(Toks) of
        {ok, Form} ->
            Form;
        {error, {Pos, Mod, Msg}} ->
            error({elda_error, Pos, lists:flatten(Mod:format_error(Msg))})
    end.

%% =================================================
%% FORMS -> BEAM -> LOADED MODULE
%% =================================================

compile_forms(Forms, Path) ->
    case compile:forms(Forms, [return_errors, return_warnings, {source, Path}]) of
        {ok, Mod, Bin, Warnings} ->
            code:purge(Mod),                              % drop old code so reloading works
            {module, Mod} = code:load_binary(Mod, Path, Bin),
            {ok, Mod, diagnostics(Warnings)};
        {error, Errors, _Warnings} ->
            {error, diagnostics(Errors)}
    end.

%% [{File, [{Pos, Module, Descriptor}]}]  ->  [{Pos, Message}]
diagnostics(List) ->
    [{Pos, lists:flatten(Mod:format_error(Desc))}
     || {_File, Items} <- List, {Pos, Mod, Desc} <- Items].

%% =================================================
%% PRINTING
%% =================================================

report(Path, {ok, _Mod, Warnings}) ->
    print(Path, "warning", Warnings);
report(Path, {error, Errors}) ->
    print(Path, "error", Errors).

print(Path, Kind, Items) ->
    [io:format("~ts:~s ~s: ~ts~n", [Path, fmt_pos(Pos), Kind, Msg]) || {Pos, Msg} <- Items],
    ok.

fmt_pos({L, C}) -> io_lib:format("~p:~p:", [L, C]);
fmt_pos(none)   -> "";
fmt_pos(L)      -> io_lib:format("~p:", [L]).

% compile(Path) ->
%     case file:read_file(Path) of
%         {ok, Bin} ->
%             io:format("========ELDA================~n", []),
%             Result = elda_scan:scan(unicode:characters_to_list(Bin)),
%             io:format("~p~n", [Result]);
%             % Src = strip_comments(unicode:characters_to_list(Bin)),
%             % io:format("========ELDA================~n", []),
%             % {ok, Tokens, _EndLoc} = erl_scan:string(Src, {1,1}),
%             % {ModToks, Tokens2} = build_module(Tokens),
%             % {ExportToks, Tokens3, PubMap} = build_exports(Tokens2),
%             % {ok, ModToks ++ ExportToks ++ Tokens3, PubMap};
%         {error, Reason} ->
%             {error, {Path, file:format_error(Reason)}}
%     end.