-module(elda).
-export([compile/1, compile/2, compile_string/2, compile_string/3, format_diagnostics/3,
         parse_tokens/1]).

%% Functions from the runtime library that every Elda module can call
%% without a prefix (unless it defines a function with the same name/arity).
-define(PRELUDE, {elda_io, [{print, 1}, {print, 2},
                            {inspect, 1}, {inspect, 2},
                            {input, 1}]}).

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
%%   report         - print errors and warnings (leave it out in tests)
%%   {outdir, Dir}  - also write Module.beam into Dir
%%   no_load        - don't load the module into the running VM
%%                    (used by the rebar3 plugin)
%%   {default_module, Name}
%%                  - script mode: a file without a 'module' line becomes
%%                    module Name, and main/0 and main/1 are exported even
%%                    without 'pub' (used by 'elda run file.elda')
%%   no_prelude     - don't import the built-in functions
%%   export_all     - export every function (used by 'elda repl', so private
%%                    functions can be tried out). The functions that are
%%                    really public are recorded in the elda_pub attribute.
compile(Path, Opts) ->
    Result = case file:read_file(Path) of
                 {ok, Bin} ->
                     compile_string(unicode:characters_to_list(Bin), Path, Opts);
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
    compile_string(Src, Path, []).

compile_string(Src, Path, Opts) ->
    try
        {ok, Tokens, _PubMap} = elda_scan:scan(Src, Path, Opts),
        Forms0 = parse_tokens(Tokens),
        Forms = add_pub_list(add_file(add_script_exports(add_prelude(Forms0, Opts), Opts), Path),
                             Opts),
        compile_forms(Forms, Path, Opts)
    catch
        error:{elda_error, Pos, Msg} ->
            {error, [{Pos, Msg}]};
        Class:Reason:Stack ->
            {error, [{none, lists:flatten(io_lib:format(
                "internal compiler error, please report it: ~p:~p~n~p",
                [Class, Reason, Stack]))}]}
    end.

%% Tokens from elda_scan:scan -> Erlang abstract forms. Also used by the REPL.
parse_tokens(Tokens) ->
    parse_forms(split_forms(Tokens)).

%% -file("src/x.elda", 1). right after -module, so runtime stack traces
%% point at the .elda file.
add_file([ModAttr | Rest], Path) ->
    [ModAttr, {attribute, 1, file, {Path, 1}} | Rest].

%% With export_all, remember which functions are really public, so the REPL
%% can point out calls to private ones:  -elda_pub([{F, A}, ...]).
add_pub_list(Forms, Opts) ->
    case lists:member(export_all, Opts) of
        false -> Forms;
        true ->
            Pub = lists:append([Es || {attribute, _, export, Es} <- Forms]),
            [ModAttr | Rest] = Forms,
            [ModAttr, {attribute, 1, elda_pub, Pub} | Rest]
    end.

%% Script mode: export main/0 and main/1 if the file defines them,
%% so a script doesn't need 'pub'.
add_script_exports(Forms, Opts) ->
    case proplists:is_defined(default_module, Opts) of
        false -> Forms;
        true ->
            Defined  = [{N, A} || {function, _, N, A, _} <- Forms],
            Exported = lists:append([Es || {attribute, _, export, Es} <- Forms]),
            case [FA || FA <- [{main, 0}, {main, 1}],
                        lists:member(FA, Defined), not lists:member(FA, Exported)] of
                [] -> Forms;
                Mains ->
                    [ModAttr | Rest] = Forms,
                    [ModAttr, {attribute, 1, export, Mains} | Rest]
            end
    end.

%% Insert  -import(elda_io, [...]).  right after -module(...).
add_prelude(Forms, Opts) ->
    case lists:member(no_prelude, Opts) of
        true  -> Forms;
        false ->
            [ModAttr | Rest] = Forms,
            [ModAttr, {attribute, 1, import, ?PRELUDE} | Rest]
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
            error({elda_error, Pos, humanize(lists:flatten(Mod:format_error(Msg)))})
    end.

%% =================================================
%% FORMS -> BEAM -> (FILE) -> (LOADED MODULE)
%% =================================================

compile_forms(Forms, Path, Opts) ->
    ExportAll = case lists:member(export_all, Opts) of
                    true  -> [export_all, nowarn_export_all];
                    false -> []
                end,
    case compile:forms(Forms, [debug_info, return_errors, return_warnings,
                               {source, Path} | ExportAll]) of
        {ok, Mod, Bin, Warnings} ->
            ok = maybe_write_beam(Mod, Bin, Opts),
            ok = maybe_load(Mod, Bin, Path, Opts),
            {ok, Mod, diagnostics(Warnings)};
        {error, Errors, _Warnings} ->
            {error, diagnostics(Errors)}
    end.

%% {outdir, Dir}: write Dir/Module.beam
maybe_write_beam(Mod, Bin, Opts) ->
    case proplists:get_value(outdir, Opts) of
        undefined ->
            ok;
        Dir ->
            ok = filelib:ensure_dir(filename:join(Dir, "x")),
            ok = file:write_file(filename:join(Dir, atom_to_list(Mod) ++ ".beam"), Bin)
    end.

%% Load into the running VM unless no_load is given.
maybe_load(Mod, Bin, Path, Opts) ->
    case lists:member(no_load, Opts) of
        true ->
            ok;
        false ->
            code:purge(Mod),                              % drop old code so reloading works
            {module, Mod} = code:load_binary(Mod, Path, Bin),
            ok
    end.

%% [{File, [{Pos, Module, Descriptor}]}]  ->  [{Pos, Message}]
diagnostics(List) ->
    [{Pos, humanize(lists:flatten(Mod:format_error(Desc)))}
     || {_File, Items} <- List, {Pos, Mod, Desc} <- Items].

%% =================================================
%% PRINTING
%% =================================================

report(Path, {ok, _Mod, Warnings}) ->
    print(Path, "warning", Warnings);
report(Path, {error, Errors}) ->
    print(Path, "error", Errors).

% print(Path, Kind, Items) ->
%     [io:format("~ts:~s ~s: ~ts~n", [Path, fmt_pos(Pos), Kind, Msg]) || {Pos, Msg} <- Items],
%     ok.

print(Path, Kind, Items) ->
    io:put_chars(format_diagnostics(Path, Kind, Items)).

fmt_pos({L, C}) -> io_lib:format("~p:~p:", [L, C]);
fmt_pos(none)   -> "";
fmt_pos(L)      -> io_lib:format("~p:", [L]).


%% =================================================
%% DIAGNOSTICS: "file:L:C: kind: message" plus the source line and a caret
%% =================================================

%% Items :: [{Pos, Message}]. Reads the source from Path; if it can't
%% (e.g. compile_string with a made-up path), prints the first line only.
format_diagnostics(Path, Kind, Items) ->
    Lines = case file:read_file(Path) of
                {ok, Bin} -> string:split(unicode:characters_to_list(Bin), "\n", all);
                _         -> []
            end,
    [format_one(Path, Kind, Pos, Msg, Lines) || {Pos, Msg} <- Items].

format_one(Path, Kind, Pos, Msg, Lines) ->
    Head = io_lib:format("~ts:~s ~s: ~ts~n", [Path, fmt_pos(Pos), Kind, Msg]),
    [Head | snippet(Pos, Lines)].

snippet({L, C}, Lines) when L >= 1, L =< length(Lines) ->
    Line   = lists:nth(L, Lines),
    Num    = integer_to_list(L),
    Gutter = lists:duplicate(length(Num), $\s),
    %% Keep tabs in the padding so the caret lines up under tab-indented code.
    Pad    = [case Ch of $\t -> $\t; _ -> $\s end
              || Ch <- lists:sublist(Line, C - 1)],
    io_lib:format(" ~s |~n ~s | ~ts~n ~s | ~ts^~n",
                  [Gutter, Num, Line, Gutter, Pad]);
snippet(_, _) ->
    [].

humanize("syntax error before: ';'") ->
    "unexpected new clause here; check the line above for a missing operator or an unclosed bracket";
humanize("syntax error before: ','") ->
    "unexpected new line here; check the line above for a missing operator or an unclosed bracket";
humanize("defining imported function " ++ FA) ->
    "'" ++ FA ++ "' is a built-in Elda function and can't be redefined; "
    "choose a different name";
humanize(Msg) ->
    Msg.