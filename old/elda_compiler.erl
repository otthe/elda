-module(elda_compiler).
-export([compile/1]).

compile(Forms) ->
    {ok, Mod, Bin} = compile:forms(Forms),
    code:load_binary(Mod, "mod_sub.elda", Bin),
    mod_sub:returns_something().