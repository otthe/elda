-module(elda).
-export([scan_file/1]).

%%  r3:compile().
%%  elda:scan_file("test/mod_sub.elda").

scan_file(Path) ->
    case file:read_file(Path) of
        {ok, Bin} ->
            {ok, Tokens} = elda_lexer:scan(unicode:characters_to_list(Bin)),
            elda_parser:parse(Tokens);
        {error, Reason} ->
            {error, {Path, file:format_error(Reason)}}
    end.