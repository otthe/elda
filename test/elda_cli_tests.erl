-module(elda_cli_tests).
-include_lib("eunit/include/eunit.hrl").

%% Tests for the pieces behind the `elda` command: script mode, the REPL's
%% evaluator and input check, the test assertions, and projects.

%% =================================================
%% SCRIPT MODE
%% =================================================

script_mode_test() ->
    Src = "main() -> hello\n"
          "helper() -> main()\n",
    ?assertMatch({ok, my_script, _},
                 elda:compile_string(Src, "inline", [{default_module, my_script}])),
    ?assertEqual(hello, my_script:main()).          % exported without pub

script_mode_main1_test() ->
    Src = "main(Args) -> length(Args)\n",
    {ok, s1, _} = elda:compile_string(Src, "inline", [{default_module, s1}]),
    ?assertEqual(2, s1:main(["a", "b"])).

script_mode_module_line_wins_test() ->
    Src = "module named\npub main() -> ok\n",
    ?assertMatch({ok, named, _},
                 elda:compile_string(Src, "inline", [{default_module, other}])).

no_module_line_without_script_mode_test() ->
    ?assertMatch({error, [{{1, 1}, "file must start with 'module name'"}]},
                 elda:compile_string("main() -> ok\n", "inline")).

%% =================================================
%% REPL
%% =================================================

repl_eval_test() ->
    B0 = erl_eval:new_bindings(),
    {42, B1} = elda_repl:eval("X = 21 * 2\n", B0),
    ?assertMatch({43, _}, elda_repl:eval("X + 1\n", B1)),
    ?assertMatch({other, _},
                 elda_repl:eval("case X % 4\n    0 -> zero\n    _ -> other\nend\n", B1)),
    ?assertError({elda_error, _, _}, elda_repl:eval("case X 1 -> a end\n", B1)).

repl_private_functions_test_() ->
    Src = "module rp\n"
          "sum(X, Y) -> X + Y\n"
          "pub double(X) -> sum(X, X)\n",
    {setup,
     fun() -> {ok, rp, _} = elda:compile_string(Src, "inline", [export_all]) end,
     fun(_) ->
         B = erl_eval:new_bindings(),
         [%% the real public functions are recorded
          ?_assertEqual([{double, 1}], proplists:get_value(elda_pub, rp:module_info(attributes))),
          %% a qualified call to a private function works, with a note
          ?_assertEqual({{8, B}, "(note: rp:sum/2 is private, so this call only works in "
                                 "the shell. Add 'pub' to call it from other modules.)\n"},
                        output(fun() -> elda_repl:eval("rp:sum(4, 4)\n", B) end)),
          %% ... mentioned once per input
          ?_assertEqual({{[2, 4], B}, "(note: rp:sum/2 is private, so this call only works in "
                                      "the shell. Add 'pub' to call it from other modules.)\n"},
                        output(fun() -> elda_repl:eval("[rp:sum(1, 1), rp:sum(2, 2)]\n", B) end)),
          %% public functions: no note
          ?_assertEqual({{8, B}, ""}, output(fun() -> elda_repl:eval("rp:double(4)\n", B) end)),
          %% with a current module, unqualified calls go to it, without a note
          ?_assertEqual({{8, B}, ""},
                        output(fun() -> elda_repl:eval("sum(4, 4)\n", B, #{module => rp}) end)),
          %% built-ins still work with a current module
          ?_assertEqual({{"hi", B}, "\"hi\"\n"},
                        output(fun() -> elda_repl:eval("inspect(\"hi\")\n", B, #{module => rp}) end)),
          %% without a current module, sum/2 is unknown
          ?_assertError({undefined_function, {sum, 2}}, elda_repl:eval("sum(4, 4)\n", B))]
     end}.

%% Normal builds export only pub functions.
no_export_all_by_default_test() ->
    {ok, nea, _} = elda:compile_string("module nea\nsum(X, Y) -> X + Y\npub f() -> sum(1, 2)\n",
                                       "inline"),
    ?assertNot(erlang:function_exported(nea, sum, 2)),
    ?assertEqual(undefined, proplists:get_value(elda_pub, nea:module_info(attributes))).

needs_more_test_() ->
    [?_assert(elda_scan:needs_more("case X\n")),
     ?_assert(elda_scan:needs_more("X = 1 +\n")),
     ?_assert(elda_scan:needs_more("foo(1,\n")),
     ?_assert(elda_scan:needs_more("F = fun(Y) ->\n")),
     ?_assert(elda_scan:needs_more("\"unterminated\n")),
     ?_assertNot(elda_scan:needs_more("X = 1\n")),
     ?_assertNot(elda_scan:needs_more("case X\n    0 -> a\nend\n")),
     ?_assertNot(elda_scan:needs_more("# just a comment\n"))].

%% =================================================
%% ASSERTIONS FOR TESTS WRITTEN IN ELDA
%% =================================================

elda_test_passes_test_() ->
    [?_assertEqual(ok, elda_test:equal(1, 1)),
     ?_assertEqual(ok, elda_test:true(true)),
     ?_assertEqual(ok, elda_test:false(false)),
     ?_assertEqual(ok, elda_test:error(badarith, fun() -> 1 div zero() end)),
     ?_assertEqual(ok, elda_test:throws(stop, fun() -> throw(stop) end))].

elda_test_fails_test_() ->
    [?_assertError({assert_equal, [{expected, 1}, {value, 1.0}]}, elda_test:equal(1, 1.0)),
     ?_assertError({assert_true, _},   elda_test:true(false)),
     ?_assertError({assert_false, _},  elda_test:false(yes)),
     ?_assertError({assert_raises, _}, elda_test:error(badarith, fun() -> ok end)),
     ?_assertError({assert_raises, _}, elda_test:throws(stop, fun() -> throw(other) end))].

zero() -> 0.

%% =================================================
%% PROJECTS: new, elda.toml, build
%% =================================================

project_test_() ->
    {setup,
     fun() ->
             {ok, Cwd} = file:get_cwd(),
             Tmp = filename:join(Cwd, "_build/elda_cli_test_tmp"),
             _ = file:del_dir_r(Tmp),
             ok = filelib:ensure_path(Tmp),
             ok = file:set_cwd(Tmp),
             Cwd
     end,
     fun(Cwd) -> file:set_cwd(Cwd) end,
     fun(_) ->
         [?_test(new_and_build())]
     end}.

new_and_build() ->
    ?assertEqual(0, silent(fun() -> elda_project:new("demo") end)),
    ?assertEqual(1, silent(fun() -> elda_project:new("demo") end)),   % exists
    ?assertEqual(1, silent(fun() -> elda_project:new("Demo") end)),   % bad name
    ok = file:set_cwd("demo"),
    {ok, P} = elda_project:find(),
    ?assertMatch(#{name := demo, version := "0.1.0", main := demo}, P),
    ?assertEqual({ok, 1}, silent(fun() -> elda_project:build_quiet(P) end)),
    ?assertEqual({ok, 0}, silent(fun() -> elda_project:build_quiet(P) end)),   % unchanged
    %% Changed content is noticed even within the same second.
    ok = file:write_file("src/demo.elda", "module demo\npub main() -> changed\n"),
    ?assertEqual({ok, 1}, silent(fun() -> elda_project:build_quiet(P) end)),
    %% A file with an error is retried on the next build.
    ok = file:write_file("src/demo.elda", "module demo\npub main( -> x\n"),
    ?assertEqual(error, silent(fun() -> elda_project:build_quiet(P) end)),
    ?assertEqual(error, silent(fun() -> elda_project:build_quiet(P) end)),
    ?assert(filelib:is_regular("_build/ebin/demo.app")),
    ok = file:set_cwd("..").

%% Run Fun with its output discarded.
silent(Fun) ->
    Old = group_leader(),
    Sink = spawn(fun Loop() ->
                         receive
                             {io_request, From, Ref, _} -> From ! {io_reply, Ref, ok}, Loop();
                             stop -> ok
                         end
                 end),
    group_leader(Sink, self()),
    try Fun()
    after
        group_leader(Old, self()),
        Sink ! stop
    end.

%% Run Fun and return {Result, Output}.
output(Fun) ->
    Old = group_leader(),
    Self = self(),
    Collector = spawn(fun() -> collect(Self, []) end),
    group_leader(Collector, self()),
    try Fun() of
        Result ->
            group_leader(Old, self()),
            Collector ! {done, self()},
            receive {output, Out} -> {Result, Out} end
    after
        group_leader(Old, self())
    end.

collect(Owner, Acc) ->
    receive
        {io_request, From, Ref, {put_chars, _Enc, M, F, A}} ->
            From ! {io_reply, Ref, ok}, collect(Owner, [apply(M, F, A) | Acc]);
        {io_request, From, Ref, {put_chars, _Enc, Chars}} ->
            From ! {io_reply, Ref, ok}, collect(Owner, [Chars | Acc]);
        {io_request, From, Ref, _} ->
            From ! {io_reply, Ref, ok}, collect(Owner, Acc);
        {done, Pid} ->
            Pid ! {output, unicode:characters_to_list(lists:reverse(Acc))}
    end.
