-module(elda_cli).
-export([main/1]).

%% The `elda` command. Built as an escript by `rebar3 escriptize`
%% (see rebar.config); this module is its entry point.
%%
%%   elda new <name>        create a project
%%   elda build             compile the project
%%   elda run [args]        build, then call main()
%%   elda run <file.elda>   run a single file, no project needed
%%   elda shell             interactive shell, reloads files on save
%%   elda test              build, then run the tests in test/
%%   elda eject             write rebar3 files, to continue with rebar3
%%   elda version | help

main(Args) ->
    %% Read and print text as UTF-8, so "öä" works in input and output.
    ok = io:setopts(standard_io, [{encoding, unicode}]),
    ok = io:setopts(standard_error, [{encoding, unicode}]),
    halt(dispatch(Args)).

dispatch(["new", Name])           -> elda_project:new(Name);
dispatch(["new" | _])             -> usage("elda new <name>");
dispatch(["build"])               -> in_project(fun elda_project:build/1);
dispatch(["run", File | Args]) ->
    case filename:extension(File) of
        ".elda" -> elda_runner:run_file(File, Args);
        _       -> in_project(fun(P) -> elda_runner:run_project(P, [File | Args]) end)
    end;
dispatch(["run"])                 -> in_project(fun(P) -> elda_runner:run_project(P, []) end);
dispatch([Shell]) when Shell =:= "shell"; Shell =:= "repl" ->
    case elda_project:find() of
        {ok, P}           -> elda_repl:start(P);
        {error, no_project} -> elda_repl:start(none);
        {error, Msg}      -> fail(Msg)
    end;
dispatch(["test"])                -> in_project(fun elda_project:test/1);
dispatch(["eject"])               -> in_project(fun elda_project:eject/1);
dispatch([V]) when V =:= "version"; V =:= "--version"; V =:= "-v" ->
    io:format("elda ~s~n", [version()]),
    0;
dispatch([H]) when H =:= "help"; H =:= "--help"; H =:= "-h" ->
    help(),
    0;
dispatch([]) ->
    help(),
    0;
dispatch([Cmd | _]) ->
    io:format(standard_error, "elda: unknown command '~ts'~n~n", [Cmd]),
    help(),
    1.

%% Run Fun(Project) when the current folder is an Elda project.
in_project(Fun) ->
    case elda_project:find() of
        {ok, Project}       -> Fun(Project);
        {error, no_project} -> fail("no elda.toml here. Create a project with "
                                    "'elda new <name>', or run a single file "
                                    "with 'elda run <file.elda>'.");
        {error, Msg}        -> fail(Msg)
    end.

fail(Msg) ->
    io:format(standard_error, "elda: ~ts~n", [Msg]),
    1.

usage(Text) ->
    io:format(standard_error, "usage: ~s~n", [Text]),
    1.

version() ->
    _ = application:load(elda),
    case application:get_key(elda, vsn) of
        {ok, V}   -> V;
        undefined -> "unknown"
    end.

help() ->
    io:put_chars(
      "Elda - a simpler Erlang\n"
      "\n"
      "Usage:\n"
      "  elda new <name>        create a new project in folder <name>\n"
      "  elda run <file.elda>   run a single file (calls its main function)\n"
      "\n"
      "In a project folder (one with elda.toml):\n"
      "  elda build             compile the project\n"
      "  elda run [args]        build, then call main() of the main module\n"
      "  elda shell             start a shell; changed files reload on save\n"
      "  elda test              build, then run the tests in test/\n"
      "  elda eject             add rebar3 files, to continue with rebar3\n"
      "\n"
      "  elda version           show the version\n"
      "  elda help              show this help\n").
