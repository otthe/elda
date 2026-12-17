-module(mod_sub).
-export([main/1]).

main(HelloVar) ->
  {"öä¨", ok, aa123, 3424234.3434, "helloää", [1, asd, "xyz"], HelloVar}.

%% one line comment!

% pub main(HelloVar) ->
%   {"öä¨", ok, aa123, 3424234.3434, "helloää", [1, asd, "xyz"], HelloVar}.