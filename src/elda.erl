-module(elda).
-export([scan_file/1]).

scan_file(Path) ->
    case file:read_file(Path) of
        {ok, Bin} ->
            elda_lexer:scan(unicode:characters_to_list(Bin));
        {error, Reason} ->
            {error, {Path, file:format_error(Reason)}}
    end.