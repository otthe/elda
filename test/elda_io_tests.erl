-module(elda_io_tests).
-include_lib("eunit/include/eunit.hrl").

println_test_() ->
    [?_assertEqual("hello\n",     out(fun() -> elda_io:println("hello") end)),
     ?_assertEqual("42\n",        out(fun() -> elda_io:println(42) end)),
     ?_assertEqual("[1,2,3]\n",   out(fun() -> elda_io:println([1, 2, 3]) end)),
     ?_assertEqual("hej\n",       out(fun() -> elda_io:println(<<"hej">>) end)),
     ?_assertEqual("öä\n",        out(fun() -> elda_io:println("öä") end)),
     ?_assertEqual("<<255>>\n",   out(fun() -> elda_io:println(<<255>>) end)),
     ?_assertEqual("{ok,1}\n",    out(fun() -> elda_io:println({ok, 1}) end)),
     ?_assertEqual("\n",          out(fun() -> elda_io:println([]) end)),  % [] == ""
     ?_assertEqual("3 items\n",   out(fun() -> elda_io:println("~p items", [3]) end)),
     ?_assertEqual("3 items\n",   out(fun() -> elda_io:println(<<"~p items">>, [3]) end))].

print_test() ->
    ?assertEqual("ok", out(fun() -> elda_io:print(ok) end)).

inspect_test_() ->
    [?_assertEqual("\"hi\"\n",    out(fun() -> elda_io:inspect("hi") end)),
     ?_assertEqual("total: 5\n",  out(fun() -> elda_io:inspect(total, 5) end)),
     ?_assertEqual("n: [1,2]\n",  out(fun() -> elda_io:inspect("n", [1, 2]) end)),
     ?_assertEqual(42, silent(fun() -> elda_io:inspect(42) end)),
     ?_assertEqual(42, silent(fun() -> elda_io:inspect(x, 42) end))].


%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%% INPUT
%%%%%%%%%%%%%%%%%%%%%%%%%%%%
input_test_() ->
    [?_assertEqual({"Ada", "Name: "}, run(["Ada\n"],   fun() -> elda_io:input("Name: ") end)),
     ?_assertEqual({"Ada", "Name: "}, run(["Ada\r\n"], fun() -> elda_io:input("Name: ") end)),
     ?_assertEqual({"öä",  "> "},     run(["öä\n"],    fun() -> elda_io:input("> ") end)),
     ?_assertEqual({"",    "> "},     run(["\n"],      fun() -> elda_io:input("> ") end)),
     ?_assertEqual({eof,   "> "},     run([],          fun() -> elda_io:input("> ") end)),
     ?_assertEqual({"x",   "name"},   run(["x\n"],     fun() -> elda_io:input(name) end))].

read_int_test_() ->
    [?_assertEqual({42, "N: "},  run([" 42 \n"], fun() -> elda_io:read_int("N: ") end)),
     ?_assertEqual({-7, "N: "},  run(["-7\n"],   fun() -> elda_io:read_int("N: ") end)),
     ?_assertEqual({42, "N: please enter a whole number\n"
                        "N: please enter a whole number\n"
                        "N: "},
                   run(["abc\n", "12x\n", "42\n"], fun() -> elda_io:read_int("N: ") end)),
     ?_assertEqual({eof, "N: please enter a whole number\nN: "},
                   run(["abc\n"], fun() -> elda_io:read_int("N: ") end))].

read_number_test_() ->
    [?_assertEqual({3.5, "> "}, run(["3.5\n"], fun() -> elda_io:read_number("> ") end)),
     ?_assertEqual({10,  "> "}, run(["10\n"],  fun() -> elda_io:read_number("> ") end)),
     ?_assertEqual({2.0, "> please enter a number\n> "},
                   run(["two\n", "2.0\n"], fun() -> elda_io:read_number("> ") end))].

confirm_test_() ->
    [?_assertEqual({true,  "Go? [y/n] "}, run(["y\n"],   fun() -> elda_io:confirm("Go?") end)),
     ?_assertEqual({true,  "Go? [y/n] "}, run(["YES\n"], fun() -> elda_io:confirm("Go?") end)),
     ?_assertEqual({false, "Go? [y/n] "}, run(["n\n"],   fun() -> elda_io:confirm("Go?") end)),
     ?_assertEqual({false, "Go? [y/n] "}, run([],        fun() -> elda_io:confirm("Go?") end)),
     ?_assertEqual({true,  "Go? [y/n] please answer y or n\nGo? [y/n] "},
                   run(["maybe\n", "y\n"], fun() -> elda_io:confirm("Go?") end))].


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