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

%% =================================================
%% Output capture: run Fun with a fake group leader that collects
%% everything printed. Returns the output as a string.
%% =================================================

out(Fun) ->
    {_Result, Output} = capture(Fun),
    Output.

silent(Fun) ->
    {Result, _Output} = capture(Fun),
    Result.

capture(Fun) ->
    Old = group_leader(),
    GL = spawn(fun() -> gl_loop([]) end),
    group_leader(GL, self()),
    try
        Result = Fun(),
        GL ! {get, self()},
        receive {output, Out} -> {Result, Out} end
    after
        group_leader(Old, self())
    end.

gl_loop(Acc) ->
    receive
        {io_request, From, ReplyAs, Req} ->
            From ! {io_reply, ReplyAs, ok},
            gl_loop([chars(Req) | Acc]);
        {get, Pid} ->
            Pid ! {output, unicode:characters_to_list(lists:reverse(Acc))}
    end.

chars({put_chars, _Enc, Chars})       -> Chars;
chars({put_chars, _Enc, M, F, A})     -> apply(M, F, A);
chars({put_chars, Chars})             -> Chars;
chars({put_chars, M, F, A})           -> apply(M, F, A);
chars(_)                              -> [].