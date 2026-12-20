-module(elda_runner).
-export([run/1]).

run(Module) ->
    try 
        Module:main(),
        halt(0)
    catch
        Class:Reason:Stacktrace ->
            io:format(standard_error,
                "Runtime error: ~p:~p~n~p~n",
                [Class, Reason, Stacktrace]),
        halt(1)
    end.