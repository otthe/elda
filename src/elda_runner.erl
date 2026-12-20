-module(elda_runner).
-export([run/1, run_file/2, run_project/2, call_main/2]).

%% Running Elda programs for `elda run`.
%%
%% A program starts in its main function. If the module exports main/1,
%% it gets the command-line arguments as a list of strings; otherwise
%% main/0 is called.

%% Run Module:main() and stop the VM: exit status 0 on success, 1 on a crash.
run(Module) ->
    halt(call_main(Module, [])).

%% elda run file.elda [args]: compile a single file in memory and run it.
%% The file may leave out the 'module' line (script mode); the module is
%% then named after the file, and main doesn't need 'pub'.
run_file(File, Args) ->
    case module_name(File) of
        {error, Msg} ->
            io:format(standard_error, "elda: ~ts~n", [Msg]),
            1;
        {ok, Default} ->
            case elda:compile(File, [{default_module, Default}]) of
                {ok, Mod, Warnings} ->
                    print_diagnostics(File, "warning", Warnings),
                    call_main(Mod, Args);
                {error, Errors} ->
                    print_diagnostics(File, "error", Errors),
                    1
            end
    end.

%% elda run [args] in a project: build, then run the main module.
run_project(#{main := Main} = Project, Args) ->
    case elda_project:build_quiet(Project) of
        error ->
            1;
        {ok, _} ->
            true = code:add_patha(elda_project:ebin(Project)),
            call_main(Main, Args)
    end.

%% Call Mod:main/1 or Mod:main/0. Returns the exit status.
call_main(Mod, Args) ->
    case code:ensure_loaded(Mod) of
        {module, Mod} ->
            Arity = case erlang:function_exported(Mod, main, 1) of
                        true  -> 1;
                        false ->
                            case erlang:function_exported(Mod, main, 0) of
                                true  -> 0;
                                false -> none
                            end
                    end,
            invoke(Mod, Arity, Args);
        {error, _} ->
            io:format(standard_error, "elda: module ~ts not found~n", [Mod]),
            1
    end.

invoke(Mod, none, _Args) ->
    io:format(standard_error,
              "elda: ~ts has no main function. Add one, for example:~n~n"
              "    pub main() ->~n"
              "        print(\"hello\")~n", [Mod]),
    1;
invoke(Mod, Arity, Args) ->
    try
        case Arity of
            1 -> Mod:main(Args);
            0 -> Mod:main()
        end,
        0
    catch
        Class:Reason:Stack ->
            print_crash(Class, Reason, Stack),
            1
    end.

%% =================================================
%% Helpers
%% =================================================

module_name(File) ->
    Base = filename:basename(File, ".elda"),
    case Base of
        [C | _] when C >= $a, C =< $z ->
            case lists:all(fun valid_char/1, Base) of
                true  -> {ok, list_to_atom(Base)};
                false -> bad_name(File)
            end;
        _ ->
            bad_name(File)
    end.

valid_char(C) ->
    (C >= $a andalso C =< $z) orelse (C >= $A andalso C =< $Z) orelse
    (C >= $0 andalso C =< $9) orelse C =:= $_.

bad_name(File) ->
    {error, io_lib:format("can't use '~ts' as a module name: file names must start "
                          "with a lowercase letter and contain only letters, digits "
                          "and underscores", [filename:basename(File)])}.

print_diagnostics(_File, _Kind, []) -> ok;
print_diagnostics(File, Kind, Items) ->
    io:put_chars(standard_error, elda:format_diagnostics(File, Kind, Items)).

%% A crash in the user's program: the reason, then where it happened,
%% with .elda file names and line numbers.
print_crash(Class, Reason, Stack) ->
    io:format(standard_error, "** ~p: ~tp~n", [Class, Reason]),
    [io:format(standard_error, "   ~ts~n", [frame(F)])
     || F <- Stack, not internal(F)],
    ok.

frame({M, F, A, Loc}) ->
    Arity = case is_list(A) of true -> length(A); false -> A end,
    Where = case {proplists:get_value(file, Loc), proplists:get_value(line, Loc)} of
                {undefined, _}  -> "";
                {File, undefined} -> io_lib:format(" (~ts)", [File]);
                {File, Line}    -> io_lib:format(" (~ts, line ~p)", [File, Line])
            end,
    io_lib:format("in ~ts:~ts/~p~ts", [M, F, Arity, Where]).

%% Hide the frames of this module and of escript itself.
internal({M, _, _, _}) ->
    lists:member(M, [?MODULE, elda_cli, escript, erl_eval, init]).
