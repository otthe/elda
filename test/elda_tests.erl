-module(elda_tests).
-include_lib("eunit/include/eunit.hrl").

%% Run with:  rebar3 eunit
%% Every .elda file lives in test/. Each "ok" file is compiled and loaded
%% once (setup), then its functions are called. Each "err" file must fail
%% with the expected position and message.

%% =================================================
%% HELPERS
%% =================================================

load(File) ->
    {ok, Mod, _Warnings} = elda:compile("test/" ++ File, []),
    Mod.

errors(File) ->
    {error, Errors} = elda:compile("test/" ++ File, []),
    Errors.

%% =================================================
%% FILES THAT MUST COMPILE AND RUN
%% =================================================

of_test_() ->
    {setup, fun() -> load("of_test.elda") end,
     fun(_) ->
         [?_assertEqual(zero,                  of_test:classify(0)),
          ?_assertEqual({ok, 3},               of_test:safe_div(7, 2)),
          ?_assertEqual({error, div_by_zero},  of_test:safe_div(1, 0))]
     end}.

layout_test_() ->
    {setup, fun() -> load("layout_test.elda") end,
     fun(_) ->
         [?_assertEqual(zero,                  layout_test:classify(0)),
          ?_assertEqual(other,                 layout_test:classify(5)),
          ?_assertEqual({6, 7},                layout_test:calc(3)),
          ?_assertEqual(1,                     layout_test:fact(0)),
          ?_assertEqual(120,                   layout_test:fact(5)),
          ?_assertEqual({ok, 3},               layout_test:safe_div(7, 2)),
          ?_assertEqual({error, div_by_zero},  layout_test:safe_div(1, 0)),
          ?_assertEqual([4, 6],                layout_test:mapper([1, 2]))]
     end}.

guard_test_() ->
    {setup, fun() -> load("guard_test.elda") end,
     fun(_) ->
         [?_assertEqual(world,                 guard_test:hello()),
          ?_assertEqual({ok, <<"a">>, 20, <<"e">>},
                        guard_test:register(<<"a">>, 20, <<"e">>)),
          ?_assertEqual({error, invalid},      guard_test:register(<<"a">>, 17, <<"e">>)),
          ?_assertEqual({error, invalid},      guard_test:register(1, 2, 3)),
          ?_assertEqual(small,                 guard_test:check(5)),
          ?_assertEqual(other,                 guard_test:check(50)),
          ?_assertEqual(other,                 guard_test:check(-1))]
     end}.

guard_ok_test_() ->
    {setup, fun() -> load("guard_ok.elda") end,
     fun(_) ->
         [?_assertEqual(small,   guard_ok:range(5)),
          ?_assertEqual(number,  guard_ok:range(50)),
          ?_assertEqual(number,  guard_ok:range(2.5)),
          ?_assertEqual(other,   guard_ok:range(a)),
          ?_assertEqual(yes,     guard_ok:has_key(a, #{a => 1})),
          ?_assertEqual(no,      guard_ok:has_key(b, #{a => 1})),
          ?_assertEqual(no,      guard_ok:has_key(a, not_a_map)),
          ?_assertEqual(true,    guard_ok:first_ok({ok, 1})),
          ?_assertEqual(false,   guard_ok:first_ok({error, 1})),
          ?_assertEqual(pos,     guard_ok:sign(3)),
          ?_assertEqual(nonpos,  guard_ok:sign(-3)),
          ?_assertEqual(nonpos,  guard_ok:sign(0)),
          ?_assertEqual([2, 4],  guard_ok:evens([1, 2, 3, 4, a]))]
     end}.

%% Non-pub functions must not be exported.
not_exported_test() ->
    load("guard_ok.elda"),
    ?assertEqual([], [F || {F, _} <- guard_ok:module_info(exports),
                           not lists:member(F, [range, has_key, first_ok, sign,
                                                evens, module_info])]).

%% =================================================
%% FILES THAT MUST FAIL WITH A SPECIFIC ERROR
%% =================================================

guard_err_comma_test() ->
    ?assertEqual([{{3, 30}, "use 'and' instead of ',' in guards"}],
                 errors("guard_err_comma.elda")).

guard_err_semi_test() ->
    ?assertEqual([{{3, 30}, "use 'or' instead of ';' in guards"}],
                 errors("guard_err_semi.elda")).

guard_err_case_test() ->
    ?assertEqual([{{5, 21}, "use 'and' instead of ',' in guards"}],
                 errors("guard_err_case.elda")).

guard_err_fun_test() ->
    ?assertEqual([{{4, 22}, "use 'and' instead of ',' in guards"}],
                 errors("guard_err_fun.elda")).

%% =================================================
%% INLINE ERROR CASES (no file needed)
%% =================================================

err(Src) ->
    {error, Errors} = elda:compile_string(Src, "inline"),
    Errors.

rejected_keywords_test_() ->
    [?_assertMatch([{_, "use 'and' instead of 'andalso'"}],
                   err("module m\npub f(X) -> X andalso true\n")),
     ?_assertMatch([{_, "'if' is not supported; use case instead"}],
                   err("module m\npub f(X) ->\n    if X -> a end\n")),
     ?_assertMatch([{_, "'of' is not needed; put case clauses on the next line"}],
                   err("module m\npub f(X) ->\n    case X of\n        _ -> a\n    end\n")),
     ?_assertMatch([{{3, 14}, "case clauses must start on a new line"}],
                   err("module m\npub f(X) ->\n    case X _ -> a end\n")),
     ?_assertMatch([{_, "pub is only allowed on top-level functions"}],
                   err("module m\npub f(X) ->\n    case X\n        _ -> pub g() -> a\n    end\n"))].

%%==========================================
%% BLOCK TEST
%%=========================================
begin_block_test() ->
    Src = "module bb\n"
          "pub block() ->\n"
          "    begin\n"
          "        X = 2\n"
          "        Y = 3\n"
          "        X * Y\n"
          "    end\n"
          "pub after_it() -> ok\n",
    ?assertMatch({ok, bb, _}, elda:compile_string(Src, "inline")),
    ?assertEqual(6,  bb:block()),
    ?assertEqual(ok, bb:after_it()).


%% =================================================
%% RECORDS
%% =================================================
records_rejected_test_() ->
    Msg = "records are not supported; use maps instead",
    [?_assertMatch([{{3, 5}, Msg}],
                   err("module m\npub f() ->\n    #person{name = 1}\n")),
     ?_assertMatch([{{2, 14}, Msg}],
                   err("module m\npub f(X) -> X#person.name\n"))].

maps_still_work_test() ->
    Src = "module mp\n"
          "pub new() -> #{a => 1}\n"
          "pub update(M) -> M#{a := 2}\n",
    ?assertMatch({ok, mp, _}, elda:compile_string(Src, "inline")),
    ?assertEqual(#{a => 2}, mp:update(mp:new())).

%% =================================================
%% BEHAVIOURS
%% =================================================
counter_test_() ->
    {setup,
     fun() -> load("counter.elda"), {ok, _} = counter:start() end,
     fun(_) -> counter:stop() end,
     fun(_) ->
         [?_assertEqual(0, counter:value()),
          ?_assertEqual(ok, counter:increment()),
          ?_assertEqual(1, counter:value())]
     end}.

behaviour_attribute_test() ->
    load("counter.elda"),
    ?assert(lists:member({behaviour, [gen_server]}, counter:module_info(attributes))).

behavior_spelling_test() ->
    Src = "module sp\nbehavior gen_server\n"
          "pub init(_) -> {ok, s}\n"
          "pub handle_call(_, _, S) -> {reply, ok, S}\n"
          "pub handle_cast(_, S) -> {noreply, S}\n",
    ?assertMatch({ok, sp, []}, elda:compile_string(Src, "inline")).

missing_callback_warns_test() ->
    Src = "module mc\nbehaviour gen_server\n"
          "pub handle_call(_, _, S) -> {reply, ok, S}\n"
          "pub handle_cast(_, S) -> {noreply, S}\n",
    {ok, mc, Warnings} = elda:compile_string(Src, "inline"),
    ?assert(lists:any(fun({_, W}) -> string:find(W, "init/1") =/= nomatch end, Warnings)).

%% ==========================================================
%% arity test
%% ==========================================================
same_name_different_arity_test() ->
    Src = "module ar\n"
          "pub f(X) -> X\n"
          "pub f(X, Y) -> X + Y\n",
    ?assertMatch({ok, ar, _}, elda:compile_string(Src, "inline")),
    ?assertEqual(1, ar:f(1)),
    ?assertEqual(3, ar:f(1, 2)).


multiline_args_test() ->
    Src = "module mla\n"
          "pub sum_list() ->\n"
          "    lists:foldl(\n"
          "        fun(X, Acc) ->\n"
          "            Y = X * 2\n"
          "            Y + Acc\n"
          "        end,\n"
          "        0,\n"
          "        [1, 2, 3])\n"
          "pub msg() ->\n"
          "    lists:flatten(io_lib:format(\"a \"\n"
          "                                \"b\", []))\n",
    ?assertMatch({ok, mla, _}, elda:compile_string(Src, "inline")),
    ?assertEqual(12, mla:sum_list()),
    ?assertEqual("a b", mla:msg()).

missing_comma_test_() ->
    Msg = "missing ',' between items",
    [?_assertMatch([{{3, 31}, Msg}],
                   err("module m\npub f() ->\n    lists:foreach(fun(X) -> X end\n        [1])\n")),
     ?_assertMatch([{{4, 9}, Msg}],
                   err("module m\npub f() ->\n    [\n        a\n        b\n    ]\n"))].


%% new comparisons
comparison_ops_test() ->
    Src = "module cmp\n"
          "pub eq(A, B) -> A == B\n"
          "pub ne(A, B) -> A != B\n"
          "pub le(A, B) -> A <= B\n"
          "pub bits(Bin) -> [X || <<X>> <= Bin]\n"
          "pub send(Pid) -> Pid ! hello\n",
    ?assertMatch({ok, cmp, _}, elda:compile_string(Src, "inline")),
    ?assertEqual(true,  cmp:eq(1, 1)),
    ?assertEqual(false, cmp:eq(1, 1.0)),          % exact, unlike Erlang's ==
    ?assertEqual(true,  cmp:ne(1, 1.0)),
    ?assertEqual(true,  cmp:le(2, 2)),
    ?assertEqual(false, cmp:le(3, 2)),
    ?assertEqual([1, 2], cmp:bits(<<1, 2>>)),     % <= still a generator after >>
    ?assertEqual(hello, cmp:send(self())).

comparison_rejected_test_() ->
    [?_assertMatch([{_, "use '==' instead of '=:='"}], err("module m\npub f(A, B) -> A =:= B\n")),
     ?_assertMatch([{_, "use '!=' instead of '=/='"}], err("module m\npub f(A, B) -> A =/= B\n")),
     ?_assertMatch([{_, "use '!=' instead of '/='"}],  err("module m\npub f(A, B) -> A /= B\n")),
     ?_assertMatch([{_, "use '<=' instead of '=<'"}],  err("module m\npub f(A, B) -> A =< B\n"))].

macros_test() ->
    Src = "module mac\n"
          "pub info() -> {?MODULE, ?MODULE_STRING, ?LINE}\n"
          "pub fn_info(A, B) -> {?FUNCTION_NAME, ?FUNCTION_ARITY, A % B}\n"
          "pub in_fun() -> (fun() -> ?FUNCTION_NAME end)()\n"
          "pub file() -> ?FILE\n"
          "pub q() -> $?\n",
    ?assertMatch({ok, mac, _}, elda:compile_string(Src, "my/mac.elda")),
    ?assertEqual({mac, "mac", 2}, mac:info()),
    ?assertEqual({fn_info, 2, 1}, mac:fn_info(7, 3)),   % % still means rem
    ?assertEqual(in_fun, mac:in_fun()),
    ?assertEqual("my/mac.elda", mac:file()),
    ?assertEqual($?, mac:q()).

unknown_macro_test() ->
    ?assertMatch([{{2, 12}, "unknown macro '?FOO'; only built-in macros are supported"}],
                 err("module m\npub f() -> ?FOO\n")).



prelude_test() ->
    Src = "module pre\n"
          "pub hello() -> inspect(greeting, \"hi\")\n",
    ?assertMatch({ok, pre, _}, elda:compile_string(Src, "inline")),
    ?assertEqual("hi", pre:hello()).        % inspect returns its argument
    
prelude_redefinition_error_test_() ->
    Msg = "'print/1' is a built-in Elda function and can't be redefined; "
          "choose a different name",
    [?_assertMatch({error, [{{3, 1}, Msg}]},
                   elda:compile_string("module r\n"
                                       "pub f() -> ok\n"
                                       "print(X) -> X\n", "inline")),
     %% other arities aren't reserved
     ?_assertMatch({ok, r2, _},
                   elda:compile_string("module r2\n"
                                       "pub print(A, B, C) -> {A, B, C}\n", "inline"))].

no_prelude_test() ->
    Src = "module np\n"
          "pub hello() -> println(\"hi\")\n",
    ?assertMatch({error, [{_, "function println/1 undefined"}]},
                 elda:compile_string(Src, "inline", [no_prelude])).