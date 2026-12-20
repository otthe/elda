-module(elda_repl).
-export([start/1, interactive/1, eval/2, eval/3]).

%% `elda shell`: an interactive Elda shell (a REPL).
%%
%% Inside a project, the project is built and loaded first, and src/ is
%% watched: when a file is saved it is recompiled and reloaded into the
%% running shell (hot code loading), without losing variables or state.
%%
%% The REPL builds the project separately, into _build/repl, with every
%% function exported, so private functions can be tried out too. When a
%% call typed at the prompt reaches a private function, a short note says
%% so: outside the REPL, that call wouldn't work. `elda build`, `elda run`
%% and `elda test` are not affected; they use _build/ebin, where only `pub`
%% functions are exported.
%%
%% `:m Module` makes Module the current module: unqualified calls such as
%% sum(4, 4) then go to it, as if typing inside that module.
%%
%% Input is evaluated with the real compiler: it is placed inside a wrapper
%% function, run through elda_scan and erl_parse, and the function body is
%% evaluated with erl_eval. Variables are kept between inputs.

-define(WRAP_LINES, 2).          % lines the wrapper adds above the input
-define(INDENT, 4).              % spaces the wrapper adds in front of each line
-define(POLL_MS, 500).           % how often the watcher checks for changes
-define(REPL_DIR, "_build/repl").

%% In a terminal on OTP 26 or newer, the shell runs inside Erlang's line
%% editor (shell:start_interactive/1), so arrow keys, history and the usual
%% editing keys work. Otherwise (input from a pipe, older OTP) it reads plain
%% lines. Returns the exit status.
start(Project) ->
    case terminal() andalso start_line_editor(Project) of
        true ->
            receive after infinity -> ok end;    % the shell process halts the VM
        false ->
            run(Project)
    end.

terminal() ->
    proplists:get_value(terminal, io:getopts(standard_io), false) =:= true.

start_line_editor(Project) ->
    try shell:start_interactive({?MODULE, interactive, [Project]}) of
        ok -> true;
        _  -> false
    catch
        error:undef -> false                     % OTP 25 and older
    end.

%% Called by shell:start_interactive/1: start the shell in a process whose
%% standard I/O is the line editor, and stop the VM when it ends.
interactive(Project) ->
    spawn(fun() ->
                  %% line_history must be passed explicitly: setting other
                  %% options without it turns the history off.
                  ok = io:setopts([{encoding, unicode}, {line_history, true}]),
                  erlang:halt(run(Project))
          end).

run(Project) ->
    case Project of
        none -> ok;
        _    -> load_project(Project)
    end,
    _ = code:ensure_loaded(elda_io),
    io:format("Elda shell (Erlang/OTP ~s). Type :help for help, :q to quit.~n",
              [erlang:system_info(otp_release)]),
    loop(#{bindings => erl_eval:new_bindings(), module => none}),
    0.

%% =================================================
%% Project loading and watching
%% =================================================

load_project(#{name := Name}) ->
    Files = elda_project:sources("src"),
    _ = elda_project:compile_changed(Files, ?REPL_DIR, [export_all]),   % errors are printed
    true = code:add_patha(?REPL_DIR),
    [code:ensure_loaded(M) || M <- modules_in(?REPL_DIR)],
    spawn_link(fun() -> watch(hashes()) end),
    io:format("Loaded project ~ts. Files in src/ reload automatically when saved.~n",
              [Name]).

modules_in(Dir) ->
    [list_to_atom(filename:basename(B, ".beam"))
     || B <- filelib:wildcard(filename:join(Dir, "*.beam"))].

%% Seen :: #{File => ContentHash} as last handled. A file is rebuilt when
%% its content changes, so a file with an error is reported once, not on
%% every check, until it is saved again with different content.
watch(Seen) ->
    timer:sleep(?POLL_MS),
    Now = hashes(),
    Changed = [F || {F, H} <- maps:to_list(Now), maps:get(F, Seen, none) =/= H],
    [rebuild(F) || F <- lists:sort(Changed)],
    watch(Now).

hashes() ->
    maps:from_list([{F, elda_project:file_hash(F)} || F <- elda_project:sources("src")]).

rebuild(File) ->
    Mod = list_to_atom(filename:basename(File, filename:extension(File))),
    case elda_project:compile_changed([File], ?REPL_DIR, [export_all]) of
        {ok, _} -> reload(Mod);
        error   -> io:format("[~ts has errors; the previous version is still loaded]~n", [File])
    end.

%% Load the new code. The BEAM keeps at most two versions of a module, so
%% the oldest must be purged first; soft_purge refuses if a process is still
%% running that oldest version, instead of killing it.
reload(Mod) ->
    case code:soft_purge(Mod) of
        true ->
            case code:load_file(Mod) of
                {module, Mod} -> io:format("[reloaded ~ts]~n", [Mod]);
                {error, Why}  -> io:format("[could not reload ~ts: ~p]~n", [Mod, Why])
            end;
        false ->
            io:format("[~ts not reloaded: a process is still running an old version. "
                      "Restart that process, or the shell.]~n", [Mod])
    end.

%% =================================================
%% The loop. State :: #{bindings, module}
%% =================================================

loop(State) ->
    case read_input(prompt(State), "") of
        eof ->
            io:format("~nbye~n");
        Src ->
            case command(string:trim(Src), State) of
                quit              -> io:format("bye~n");
                {continue, State2} -> loop(State2)
            end
    end.

prompt(#{module := none}) -> "elda> ";
prompt(#{module := Mod})  -> atom_to_list(Mod) ++ "> ".

%% Read lines until the input is complete (no open brackets or blocks).
read_input(Prompt, Acc) ->
    case io:get_line(Prompt) of
        eof when Acc =:= "" -> eof;
        eof                 -> Acc;
        {error, _}          -> eof;
        Line0 ->
            Src = Acc ++ unicode:characters_to_list(Line0),
            case elda_scan:needs_more(Src) of
                true  -> read_input(continuation(Prompt), Src);
                false -> Src
            end
    end.

continuation(Prompt) ->
    lists:duplicate(length(Prompt) - 2, $.) ++ "  ".

command("", State) ->
    {continue, State};
command(":q", _State) ->
    quit;
command(":help", State) ->
    help(),
    {continue, State};
command(":b", #{bindings := Bindings} = State) ->
    case erl_eval:bindings(Bindings) of
        []   -> io:format("no variables bound~n");
        List -> [io:format("~s = ~tp~n", [N, V]) || {N, V} <- List]
    end,
    {continue, State};
command(":f", State) ->
    io:format("all variables forgotten~n"),
    {continue, State#{bindings := erl_eval:new_bindings()}};
command(":m", State) ->
    io:format("no current module~n"),
    {continue, State#{module := none}};
command(":m " ++ Name0, State) ->
    {continue, State#{module := enter_module(string:trim(Name0), maps:get(module, State))}};
command(Src, #{bindings := Bindings, module := Mod} = State) ->
    {continue, State#{bindings := eval_print(Src, Bindings, Mod)}}.

enter_module(Name, Current) ->
    Mod = list_to_atom(Name),
    case code:ensure_loaded(Mod) of
        {module, Mod} ->
            io:format("unqualified calls now go to ~ts (:m alone to leave)~n", [Mod]),
            Mod;
        {error, _} ->
            io:format("error: there is no module ~ts~n", [Name]),
            Current
    end.

eval_print(Src, Bindings, Mod) ->
    try eval(Src, Bindings, #{module => Mod}) of
        {Value, NewBindings} ->
            io:format("~tp~n", [Value]),
            NewBindings
    catch
        error:{elda_error, Pos, Msg} ->
            io:format("error: ~ts~ts~n", [position(Pos), Msg]),
            Bindings;
        error:{Unbound, Var} when Unbound =:= unbound; Unbound =:= unbound_var ->
            io:format("error: variable ~ts is not bound~n", [Var]),
            Bindings;
        error:{undefined_function, {F, A}} ->
            io:format("error: function ~ts/~p is not defined~ts~n",
                      [F, A, undefined_hint(Mod)]),
            Bindings;
        Class:Reason ->
            io:format("** ~p: ~tp~n", [Class, Reason]),
            Bindings
    end.

undefined_hint(none) ->
    ". Call module functions with their module, e.g. lists:reverse([1, 2]),"
    " or pick a module with :m";
undefined_hint(Mod) ->
    io_lib:format(" in ~ts", [Mod]).

%% =================================================
%% Evaluation
%% =================================================

%% Evaluate one piece of Elda source. Returns {Value, NewBindings};
%% raises elda_error on syntax errors.
eval(Src, Bindings) ->
    eval(Src, Bindings, #{module => none}).

%% Ctx :: #{module := atom() | none}, the current module for unqualified calls.
eval(Src, Bindings, #{module := Mod}) ->
    Wrapped = "module elda_shell_input\n'$input'() ->\n" ++ indent(Src),
    {ok, Tokens, _PubMap} = elda_scan:scan(Wrapped, "shell"),
    Body = body(elda:parse_tokens(Tokens)),
    erase(elda_repl_noted),
    {value, Value, NewBindings} =
        erl_eval:exprs(Body, Bindings,
                       {value, fun(Name, Args) -> local_call(Mod, Name, Args) end},
                       {value, fun remote_call/2}),
    {Value, NewBindings}.

%% Unqualified calls: the built-ins (print, inspect, input) first, then the
%% current module, if one is set with :m.
local_call(Mod, Name, Args) ->
    Arity = length(Args),
    case erlang:function_exported(elda_io, Name, Arity) of
        true -> apply(elda_io, Name, Args);
        false when Mod =/= none ->
            case erlang:function_exported(Mod, Name, Arity) of
                true  -> apply(Mod, Name, Args);
                false -> erlang:error({undefined_function, {Name, Arity}})
            end;
        false ->
            erlang:error({undefined_function, {Name, Arity}})
    end.

%% Calls with a module (hangman:sum(4, 4)) and calls to funs.
remote_call({Mod, Name}, Args) ->
    note_if_private(Mod, Name, length(Args)),
    apply(Mod, Name, Args);
remote_call(Fun, Args) when is_function(Fun) ->
    apply(Fun, Args).

%% Modules built for the REPL carry the list of their real `pub` functions.
%% Calling anything else works here only because the REPL exports everything.
%% Each private function is mentioned once per input.
note_if_private(Mod, Name, Arity) ->
    case pub_list(Mod) of
        none -> ok;
        Pub ->
            Noted = case get(elda_repl_noted) of undefined -> []; L -> L end,
            case lists:member({Name, Arity}, Pub) orelse lists:member({Mod, Name, Arity}, Noted) of
                true  -> ok;
                false ->
                    put(elda_repl_noted, [{Mod, Name, Arity} | Noted]),
                    io:format("(note: ~ts:~ts/~p is private, so this call only works in the "
                              "shell. Add 'pub' to call it from other modules.)~n",
                              [Mod, Name, Arity])
            end
    end.

pub_list(Mod) ->
    try proplists:get_value(elda_pub, Mod:module_info(attributes)) of
        undefined -> none;
        Pub       -> Pub
    catch
        error:undef -> none
    end.

%% =================================================
%% Helpers
%% =================================================

body(Forms) ->
    [Body] = [B || {function, _, '$input', 0, [{clause, _, [], [], B}]} <- Forms],
    Body.

indent(Src) ->
    Pad = lists:duplicate(?INDENT, $\s),
    Lines = string:split(string:trim(Src, trailing, "\n"), "\n", all),
    lists:flatten(lists:join("\n", [Pad ++ L || L <- Lines])).

%% Positions inside the wrapper, shifted back to what the user typed.
position({L, C}) when L > ?WRAP_LINES -> io_lib:format("~p:~p: ", [L - ?WRAP_LINES, max(1, C - ?INDENT)]);
position(_)                           -> "".

help() ->
    io:put_chars(
      "Type an Elda expression and press Enter, e.g.  X = 21 * 2\n"
      "Input continues on the next line until brackets and blocks are closed.\n"
      "In a project, call your modules as usual: my_app:greeting(\"Ada\")\n"
      "Private functions can be called too, but only here in the shell.\n"
      "Files in src/ are recompiled and reloaded when you save them.\n"
      "\n"
      "Commands:\n"
      "  :m Module  make Module current: call its functions without the prefix\n"
      "  :m         no current module\n"
      "  :b         show variables\n"
      "  :f         forget all variables\n"
      "  :help      show this help\n"
      "  :q         quit (or Ctrl-D)\n").
