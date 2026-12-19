-module(mod_sub).
-export([main/2]).

main(HelloVar, _Useless) ->
  {"öä¨", ok, aa123, 3424234.3434, "helloää", [1, asd, "xyz"], HelloVar}.

binary() ->
    <<"this is binary">>.

test() ->
    'thisisvalidatom2'.

list_add() ->
    A = [1,2,3],
    B = [4,5,6],
    [A ++ B].

random_func(A) ->
    case A of
        1 -> ok;
        _ -> "hello"
    end.

%% one line comment!

% pub main(HelloVar) ->
%   {"öä¨", ok, aa123, 3424234.3434, "helloää", [1, asd, "xyz"], HelloVar}.