-module(elda_test).
-export([equal/2, true/1, false/1, error/2, throws/2]).
-compile({no_auto_import, [error/2]}).

%% Assertions for tests written in Elda. EUnit runs every exported function
%% whose name ends in _test; a test passes if it returns and fails if it
%% crashes. These functions crash with a readable report when they fail:
%%
%%   pub add_test() ->
%%       elda_test:equal(4, math:add(2, 2))
%%
%%   pub divide_test() ->
%%       elda_test:error(badarith, fun() -> math:divide(1, 0) end)

%% Expected and Actual must be exactly equal (like ==, which is =:= in Elda).
-spec equal(term(), term()) -> ok.
equal(Expected, Actual) ->
    case Expected =:= Actual of
        true  -> ok;
        false -> erlang:error({assert_equal, [{expected, Expected}, {value, Actual}]})
    end.

-spec true(term()) -> ok.
true(true)  -> ok;
true(Value) -> erlang:error({assert_true, [{expected, true}, {value, Value}]}).

-spec false(term()) -> ok.
false(false) -> ok;
false(Value) -> erlang:error({assert_false, [{expected, false}, {value, Value}]}).

%% Fun must fail with erlang:error(Reason).
-spec error(term(), fun(() -> term())) -> ok.
error(Reason, Fun) ->
    raises(error, Reason, Fun).

%% Fun must throw Value.
-spec throws(term(), fun(() -> term())) -> ok.
throws(Value, Fun) ->
    raises(throw, Value, Fun).

raises(Class, Reason, Fun) ->
    try Fun() of
        Value ->
            erlang:error({assert_raises,
                          [{expected, {Class, Reason}}, {value, {returned, Value}}]})
    catch
        Class:Reason -> ok;
        OtherClass:OtherReason ->
            erlang:error({assert_raises,
                          [{expected, {Class, Reason}}, {value, {OtherClass, OtherReason}}]})
    end.
