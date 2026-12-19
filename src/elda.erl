-module(elda).
-export([compile/1]).

compile(Path) ->
    case file:read_file(Path) of
        {ok, Bin} ->
            io:format("========ELDA================~n", []),
            Result = elda_scan:scan(unicode:characters_to_list(Bin)),
            io:format("~p~n", [Result]);
            % Src = strip_comments(unicode:characters_to_list(Bin)),
            % io:format("========ELDA================~n", []),
            % {ok, Tokens, _EndLoc} = erl_scan:string(Src, {1,1}),
            % {ModToks, Tokens2} = build_module(Tokens),
            % {ExportToks, Tokens3, PubMap} = build_exports(Tokens2),
            % {ok, ModToks ++ ExportToks ++ Tokens3, PubMap};
        {error, Reason} ->
            {error, {Path, file:format_error(Reason)}}
    end.