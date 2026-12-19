-module(elda).
-export([scan_file/1, ab_form/1]).

%%  r3:compile().
%%  elda:scan_file("test/mod_sub.elda").

ab_form(FileName) ->
    {ok, Forms} = epp:parse_file(FileName, []),
    io:format("############### Abstract form: ######### ~n", []),
    io:format("~p~n", [Forms]).

scan_file(Path) ->
    case file:read_file(Path) of
        {ok, Bin} ->
            {ok, Tokens} = elda_lexer:scan(unicode:characters_to_list(Bin)),
            io:format("~p~n", [Tokens]),
            io:format("~p~n", [ab_form("test/mod_sub.erl")]),
            Forms = elda_parser:parse(Tokens),
            elda_compiler:compile(Forms),
            io:format("-------------~n", []),
            % {1,1} line and column
            ErlScan = erl_scan:string(unicode:characters_to_list(Bin), {1,1}),
            io:format("~p~n", [ErlScan]);
        {error, Reason} ->
            {error, {Path, file:format_error(Reason)}}
    end.


% example for final structure:
% compile(Source) ->
%     case lexer:scan(Source) of
%         {ok, Tokens} ->
%             case parser:parse(Tokens) of
%                 {ok, AST} ->
%                     {ok, AST};
%                 {error, Reason} ->
%                     {error, Reason}
%             end;

%         {error, Reason} ->
%             {error, Reason}
%     end.