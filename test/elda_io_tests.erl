-module(elda_io_tests).
-include_lib("eunit/include/eunit.hrl").

%% =================================================
%% OUTPUT
%% =================================================

print_test_() ->
    [?_assertEqual("hello\n",     out(fun() -> elda_io:print("hello") end)),
     ?_assertEqual("42\n",        out(fun() -> elda_io:print(42) end)),
     ?_assertEqual("ok\n",        out(fun() -> elda_io:print(ok) end)),
     ?_assertEqual("[1,2,3]\n",   out(fun() -> elda_io:print([1, 2, 3]) end)),
     ?_assertEqual("hej\n",       out(fun() -> elda_io:print(<<"hej">>) end)),
     ?_assertEqual("öä\n",        out(fun() -> elda_io:print("öä") end)),
     ?_assertEqual("<<255>>\n",   out(fun() -> elda_io:print(<<255>>) end)),
     ?_assertEqual("{ok,1}\n",    out(fun() -> elda_io:print({ok, 1}) end)),
     ?_assertEqual("\n",          out(fun() -> elda_io:print([]) end)),  % [] == ""
     ?_assertEqual("3 items\n",   out(fun() -> elda_io:print("~p items", [3]) end)),
     ?_assertEqual("3 items\n",   out(fun() -> elda_io:print(<<"~p items">>, [3]) end))].

inspect_test_() ->
    [?_assertEqual("\"hi\"\n",    out(fun() -> elda_io:inspect("hi") end)),
     ?_assertEqual("total: 5\n",  out(fun() -> elda_io:inspect(total, 5) end)),
     ?_assertEqual("n: [1,2]\n",  out(fun() -> elda_io:inspect("n", [1, 2]) end)),
     ?_assertEqual(42, silent(fun() -> elda_io:inspect(42) end)),
     ?_assertEqual(42, silent(fun() -> elda_io:inspect(x, 42) end))].

%% =================================================
%% INPUT
%% =================================================

input_test_() ->
    [?_assertEqual({"Ada", "Name: "}, run(["Ada\n"],   fun() -> elda_io:input("Name: ") end)),
     ?_assertEqual({"Ada", "Name: "}, run(["Ada\r\n"], fun() -> elda_io:input("Name: ") end)),
     ?_assertEqual({"öä",  "> "},     run(["öä\n"],    fun() -> elda_io:input("> ") end)),
     ?_assertEqual({"",    "> "},     run(["\n"],      fun() -> elda_io:input("> ") end)),
     ?_assertEqual({eof,   "> "},     run([],          fun() -> elda_io:input("> ") end)),
     ?_assertEqual({"x",   "name"},   run(["x\n"],     fun() -> elda_io:input(name) end))].

%% =================================================
%% The exports must match the compiler's prelude list exactly: every
%% exported function is reserved in all Elda modules, so adding one here
%% is a breaking change and must be deliberate.
%% =================================================

exports_match_prelude_test() ->
    Exported = [FA || {F, _} = FA <- elda_io:module_info(exports), F =/= module_info],
    ?assertEqual(lists:sort([{print, 1}, {print, 2},
                             {inspect, 1}, {inspect, 2},
                             {input, 1}]),
                 lists:sort(Exported)).

%% =================================================
%% Fake terminal: run Fun with a group leader that collects everything
%% printed (prompts included) and answers input requests from Inputs.
%% When Inputs runs out, input requests get eof.
%% =================================================

out(Fun) ->
    {_Result, Output} = run([], Fun),
    Output.

silent(Fun) ->
    {Result, _Output} = run([], Fun),
    Result.

run(Inputs, Fun) ->
    Old = group_leader(),
    GL = spawn(fun() -> gl_loop(Inputs, []) end),
    group_leader(GL, self()),
    try
        Result = Fun(),
        GL ! {get, self()},
        receive {output, Out} -> {Result, Out} end
    after
        group_leader(Old, self())
    end.

gl_loop(Inputs, Acc) ->
    receive
        {io_request, From, ReplyAs, Req} ->
            case get_line_prompt(Req) of
                {yes, Prompt} ->
                    {Reply, Rest} = case Inputs of
                                        [Line | More] -> {Line, More};
                                        []            -> {eof, []}
                                    end,
                    From ! {io_reply, ReplyAs, Reply},
                    gl_loop(Rest, [Prompt | Acc]);
                no ->
                    From ! {io_reply, ReplyAs, ok},
                    gl_loop(Inputs, [chars(Req) | Acc])
            end;
        {get, Pid} ->
            Pid ! {output, unicode:characters_to_list(lists:reverse(Acc))}
    end.

get_line_prompt({get_line, _Enc, Prompt}) -> {yes, Prompt};
get_line_prompt({get_line, Prompt})       -> {yes, Prompt};
get_line_prompt(_)                        -> no.

chars({put_chars, _Enc, Chars})       -> Chars;
chars({put_chars, _Enc, M, F, A})     -> apply(M, F, A);
chars({put_chars, Chars})             -> Chars;
chars({put_chars, M, F, A})           -> apply(M, F, A);
chars(_)                              -> [].