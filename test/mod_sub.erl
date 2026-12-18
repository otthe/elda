-module(mod_sub).
-export([main/2]).

main(HelloVar, _Useless) ->
  {"öä¨", ok, aa123, 3424234.3434, "helloää", [1, asd, "xyz"], HelloVar}.

test() ->
    'thisisvalidatom2'.

%% one line comment!

% pub main(HelloVar) ->
%   {"öä¨", ok, aa123, 3424234.3434, "helloää", [1, asd, "xyz"], HelloVar}.