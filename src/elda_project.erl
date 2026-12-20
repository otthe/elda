-module(elda_project).
-export([find/0, new/1, build/1, build_quiet/1, test/1, eject/1,
         ebin/1, sources/1, file_hash/1, compile_changed/2, compile_changed/3]).

%% Projects for the `elda` command: elda.toml, building, tests, new, eject.
%%
%% A project is a folder with an elda.toml file:
%%
%%     name = "my_app"
%%     version = "0.1.0"
%%     main = "my_app"          # optional, defaults to name
%%
%% Layout:  src/*.elda (and *.erl)  ->  _build/ebin/*.beam
%%          test/*.elda (and *.erl) ->  _build/test/*.beam

-define(CONFIG, "elda.toml").

%% =================================================
%% FINDING AND READING A PROJECT
%% =================================================

%% Project :: #{name, version, main, root}
find() ->
    case filelib:is_regular(?CONFIG) of
        false -> {error, no_project};
        true  -> read_config(?CONFIG)
    end.

read_config(Path) ->
    {ok, Bin} = file:read_file(Path),
    Lines = string:split(unicode:characters_to_list(Bin), "\n", all),
    try parse_lines(Lines, 1, #{}) of
        #{name := Name} = Conf ->
            {ok, #{name    => list_to_atom(Name),
                   version => maps:get(version, Conf, "0.1.0"),
                   main    => list_to_atom(maps:get(main, Conf, Name)),
                   root    => element(2, file:get_cwd())}};
        _ ->
            {error, "elda.toml has no name, add a line like: name = \"my_app\""}
    catch
        throw:{bad_line, N} ->
            {error, io_lib:format("elda.toml line ~p: expected  key = \"value\"", [N])}
    end.

%% A small subset of TOML: blank lines, # comments, and  key = "value"
%% (quotes optional). Unknown keys are ignored, so the format can grow.
parse_lines([], _N, Acc) ->
    Acc;
parse_lines([Line0 | Rest], N, Acc) ->
    Line = string:trim(strip_comment(Line0)),
    case Line of
        "" ->
            parse_lines(Rest, N + 1, Acc);
        _ ->
            case string:split(Line, "=") of
                [K, V] ->
                    Key = list_to_atom(string:trim(K)),
                    parse_lines(Rest, N + 1, Acc#{Key => unquote(string:trim(V))});
                _ ->
                    throw({bad_line, N})
            end
    end.

strip_comment(Line) ->
    strip_comment(Line, false, []).
strip_comment([], _InStr, Acc)          -> lists:reverse(Acc);
strip_comment([$" | T], InStr, Acc)     -> strip_comment(T, not InStr, [$" | Acc]);
strip_comment([$# | _], false, Acc)     -> lists:reverse(Acc);
strip_comment([C | T], InStr, Acc)      -> strip_comment(T, InStr, [C | Acc]).

unquote([$" | T]) ->
    case lists:reverse(T) of
        [$" | R] -> lists:reverse(R);
        _        -> T
    end;
unquote(V) ->
    V.

ebin(_Project) -> "_build/ebin".
test_ebin()    -> "_build/test".

%% =================================================
%% BUILD
%% =================================================

%% elda build: compile changed files, write the .app file, print a summary.
build(Project) ->
    case build_quiet(Project) of
        {ok, 0}     -> io:format("Up to date.~n"), 0;
        {ok, 1}     -> io:format("Compiled 1 file.~n"), 0;
        {ok, Count} -> io:format("Compiled ~p files.~n", [Count]), 0;
        error       -> 1
    end.

%% Compile without the summary. Errors are still printed.
%% Returns {ok, NumberCompiled} | error.
build_quiet(Project) ->
    Out = ebin(Project),
    case compile_changed(sources("src"), Out) of
        {ok, Count} ->
            write_app_file(Project, Out),
            {ok, Count};
        error ->
            error
    end.

sources(Dir) ->
    lists:sort(filelib:wildcard(filename:join(Dir, "*.elda")) ++
               filelib:wildcard(filename:join(Dir, "*.erl"))).

%% Compile the files that changed since they were last compiled, or whose
%% .beam is missing. "Changed" means different content: a hash of each
%% compiled source is kept in Out/.elda_hashes. (File times only have
%% one-second resolution, which misses quick successive saves.)
%% All changed files are tried, so every error is shown in one go.
compile_changed(Files, Out) ->
    compile_changed(Files, Out, []).

%% Extra :: compiler options for every file, e.g. [export_all] for the REPL.
compile_changed(Files, Out, Extra) ->
    ok = filelib:ensure_dir(filename:join(Out, "x")),
    Hashes = read_hashes(Out),
    Changed = [{F, H} || F <- Files,
                         H <- [file_hash(F)],
                         not filelib:is_regular(beam_path(F, Out))
                             orelse maps:get(F, Hashes, none) =/= H],
    Results = [{F, H, compile_file(F, Out, Extra)} || {F, H} <- Changed],
    write_hashes(Out, lists:foldl(fun({F, H, ok}, Acc)    -> Acc#{F => H};
                                     ({F, _, error}, Acc) -> maps:remove(F, Acc)
                                  end, Hashes, Results)),
    case [F || {F, _, error} <- Results] of
        [] -> {ok, length(Changed)};
        _  -> error
    end.

file_hash(File) ->
    case file:read_file(File) of
        {ok, Bin} -> erlang:md5(Bin);
        _         -> none
    end.

beam_path(Src, Out) ->
    filename:join(Out, filename:basename(Src, filename:extension(Src)) ++ ".beam").

read_hashes(Out) ->
    case file:consult(filename:join(Out, ".elda_hashes")) of
        {ok, [Map]} when is_map(Map) -> Map;
        _                            -> #{}
    end.

write_hashes(Out, Map) ->
    ok = file:write_file(filename:join(Out, ".elda_hashes"), io_lib:format("~p.~n", [Map])).

compile_file(Src, Out, Extra) ->
    case filename:extension(Src) of
        ".elda" -> compile_elda(Src, Out, Extra);
        ".erl"  -> compile_erl(Src, Out, Extra)
    end.

compile_elda(Src, Out, Extra) ->
    Expected = list_to_atom(filename:basename(Src, ".elda")),
    case elda:compile(Src, [{outdir, Out}, no_load | Extra]) of
        {ok, Expected, Warnings} ->
            report(Src, "warning", Warnings),
            ok;
        {ok, Other, Warnings} ->
            _ = file:delete(filename:join(Out, atom_to_list(Other) ++ ".beam")),
            report(Src, "warning", Warnings),
            report(Src, "error",
                   [{{1, 1}, lists:flatten(io_lib:format(
                       "module name '~ts' does not match file name '~ts.elda'",
                       [Other, Expected]))}]),
            error;
        {error, Errors} ->
            report(Src, "error", Errors),
            error
    end.

%% Plain Erlang files in src/ are allowed too.
compile_erl(Src, Out, Extra) ->
    ExportAll = case lists:member(export_all, Extra) of
                    true  -> [export_all, nowarn_export_all];
                    false -> []
                end,
    case compile:file(Src, [{outdir, Out}, debug_info, return_errors, return_warnings
                            | ExportAll]) of
        {ok, _Mod, Warnings} ->
            report(Src, "warning", erl_diagnostics(Warnings)),
            ok;
        {error, Errors, _Warnings} ->
            report(Src, "error", erl_diagnostics(Errors)),
            error
    end.

erl_diagnostics(List) ->
    [{Pos, lists:flatten(Mod:format_error(Desc))}
     || {_File, Items} <- List, {Pos, Mod, Desc} <- Items].

report(_Src, _Kind, []) -> ok;
report(Src, Kind, Items) ->
    io:put_chars(standard_error, elda:format_diagnostics(Src, Kind, Items)).

%% _build/ebin/<name>.app, so the project can also be started with
%% application:start/1. The elda runtime is always a dependency.
write_app_file(#{name := Name, version := Vsn}, Out) ->
    Mods = lists:sort([list_to_atom(filename:basename(B, ".beam"))
                       || B <- filelib:wildcard(filename:join(Out, "*.beam"))]),
    App = {application, Name,
           [{description, atom_to_list(Name)},
            {vsn, Vsn},
            {modules, Mods},
            {registered, []},
            {applications, [kernel, stdlib, elda]}]},
    File = filename:join(Out, atom_to_list(Name) ++ ".app"),
    ok = file:write_file(File, io_lib:format("~tp.~n", [App])).

%% =================================================
%% TEST
%% =================================================

%% elda test: build src/, compile test/, run every *_tests module with EUnit.
test(Project) ->
    case build_quiet(Project) of
        error -> 1;
        {ok, _} ->
            case compile_changed(sources("test"), test_ebin()) of
                error -> 1;
                {ok, _} ->
                    true = code:add_patha(ebin(Project)),
                    true = code:add_patha(test_ebin()),
                    Mods = [list_to_atom(filename:basename(F, filename:extension(F)))
                            || F <- sources("test"),
                               lists:suffix("_tests", filename:basename(F, filename:extension(F)))],
                    run_tests(Mods)
            end
    end.

run_tests([]) ->
    io:format("No tests found. Test files are named test/<something>_tests.elda~n"),
    0;
run_tests(Mods) ->
    case eunit:test(Mods, []) of
        ok -> 0;
        _  -> 1
    end.

%% =================================================
%% NEW
%% =================================================

new(Name) ->
    case valid_name(Name) of
        false ->
            io:format(standard_error,
                      "elda: '~ts' is not a valid project name. Use lowercase letters, "
                      "digits and underscores, starting with a letter.~n", [Name]),
            1;
        true ->
            case filelib:is_file(Name) of
                true ->
                    io:format(standard_error, "elda: '~ts' already exists~n", [Name]),
                    1;
                false ->
                    create(Name),
                    io:format("Created project ~ts. Next:~n~n"
                              "    cd ~ts~n"
                              "    elda run~n~n", [Name, Name]),
                    0
            end
    end.

valid_name([C | Rest]) when C >= $a, C =< $z ->
    lists:all(fun(X) -> (X >= $a andalso X =< $z) orelse (X >= $0 andalso X =< $9)
                        orelse X =:= $_ end, Rest);
valid_name(_) ->
    false.

create(Name) ->
    write(Name, "elda.toml",
          ["name = \"", Name, "\"\n",
           "version = \"0.1.0\"\n"]),
    write(Name, ".gitignore", "_build/\n"),
    write(Name, filename:join("src", Name ++ ".elda"),
          ["module ", Name, "\n"
           "\n"
           "# 'elda run' calls main()\n"
           "pub main() ->\n"
           "    print(greeting(\"world\"))\n"
           "\n"
           "pub greeting(Name) ->\n"
           "    \"Hello, \" ++ Name ++ \"!\"\n"]),
    write(Name, filename:join("test", Name ++ "_tests.elda"),
          ["module ", Name, "_tests\n"
           "\n"
           "# 'elda test' runs every pub function whose name ends in _test\n"
           "pub greeting_test() ->\n"
           "    elda_test:equal(\"Hello, Ada!\", ", Name, ":greeting(\"Ada\"))\n"]).

write(Root, File, Content) ->
    Path = filename:join(Root, File),
    ok = filelib:ensure_dir(Path),
    ok = file:write_file(Path, unicode:characters_to_binary(Content)).

%% =================================================
%% EJECT: continue with rebar3
%% =================================================

eject(#{name := Name, version := Vsn}) ->
    AppSrc = filename:join("src", atom_to_list(Name) ++ ".app.src"),
    case [F || F <- ["rebar.config", AppSrc], filelib:is_file(F)] of
        [] ->
            write(".", "rebar.config",
                  ["{erl_opts, [debug_info]}.\n\n"
                   "%% Compiles the .elda files (build time).\n"
                   "{plugins, [\n"
                   "    {rebar3_elda, {git, \"https://github.com/otthe/rebar3_elda\", {branch, \"main\"}}}\n"
                   "]}.\n\n"
                   "%% The Elda runtime: print, inspect, input (run time).\n"
                   "{deps, [\n"
                   "    {elda, {git, \"https://github.com/otthe/elda\", {branch, \"main\"}}}\n"
                   "]}.\n"]),
            write(".", AppSrc,
                  io_lib:format("{application, ~p,~n"
                                " [{description, ~p},~n"
                                "  {vsn, ~p},~n"
                                "  {registered, []},~n"
                                "  {applications, [kernel, stdlib, elda]},~n"
                                "  {modules, []},~n"
                                "  {env, []}]}.~n", [Name, atom_to_list(Name), Vsn])),
            io:format("Wrote rebar.config and ~ts.~n"
                      "The project now also builds with rebar3 (rebar3 compile, "
                      "rebar3 shell, ...).~n"
                      "elda.toml is no longer needed by rebar3; keep it if you "
                      "still want to use the elda command.~n", [AppSrc]),
            0;
        Existing ->
            io:format(standard_error, "elda: not overwriting ~ts~n",
                      [lists:join(", ", Existing)]),
            1
    end.
