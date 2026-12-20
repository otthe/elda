-module(elda_io).
-export([print/1, print/2, inspect/1, inspect/2, input/1]).

%% Built-in functions for Elda programs. Elda imports these into every
%% module automatically, so they can be called without a prefix. They are
%% reserved: a module can't define its own print/1, print/2, inspect/1,
%% inspect/2 or input/1.
%%
%%   print("hello")                  hello
%%   print(42)                       42
%%   print("~p items", [3])          3 items
%%   X = inspect(total, 2 * 21)      total: 42      (and X = 42)
%%   Name = input("Name: ")          reads a line, without the newline
%%
%% input/1 returns eof when there is no more input (Ctrl-D, closed stdin,
%% or no terminal at all, e.g. inside a release running as a daemon).

%% =================================================
%% OUTPUT
%% =================================================

%% Print a term followed by a newline. Text (printable strings and
%% binaries) is printed as text; everything else as an Erlang term.
-spec print(term()) -> ok.
print(Term) ->
    io:put_chars([to_text(Term), $\n]).

%% io:format with a newline appended to the format string.
-spec print(io:format(), [term()]) -> ok.
print(Format, Args) ->
    io:format(with_newline(Format), Args).

%% Print a term in Erlang syntax (strings in quotes) and return it
%% unchanged, so it can wrap any expression while debugging.
-spec inspect(T) -> T.
inspect(Term) ->
    io:format("~tp~n", [Term]),
    Term.

%% Same as inspect/1, with a label:  "Label: Term".
-spec inspect(term(), T) -> T.
inspect(Label, Term) ->
    io:format("~ts: ~tp~n", [label(Label), Term]),
    Term.

%% =================================================
%% INPUT
%% =================================================

%% Show Prompt and read one line. Returns the line without the trailing
%% newline (\n or \r\n), or eof.
-spec input(term()) -> string() | eof.
input(Prompt) ->
    case io:get_line(prompt(Prompt)) of
        eof         -> eof;
        {error, _}  -> eof;
        Line        -> chomp(unicode:characters_to_list(Line))
    end.

%% =================================================
%% Helpers
%% =================================================

%% Erlang strings are lists of integers, so [104,105] and "hi" are the
%% same value. Lists that look like text are printed as text.
to_text(T) when is_list(T) ->
    case io_lib:printable_unicode_list(T) of
        true  -> T;
        false -> as_term(T)
    end;
to_text(T) when is_binary(T) ->
    case unicode:characters_to_list(T) of
        L when is_list(L) ->
            case io_lib:printable_unicode_list(L) of
                true  -> L;
                false -> as_term(T)
            end;
        _NotUtf8 ->
            io_lib:format("~w", [T])        % raw bytes: <<255>>, not <<"ÿ">>
    end;
to_text(T) ->
    as_term(T).

as_term(T) ->
    io_lib:format("~tp", [T]).

label(L) when is_atom(L)   -> atom_to_list(L);
label(L) when is_binary(L) -> L;
label(L) when is_list(L)   ->
    case io_lib:printable_unicode_list(L) of
        true  -> L;
        false -> as_term(L)
    end;
label(L) ->
    as_term(L).

prompt(P) when is_atom(P) -> atom_to_list(P);
prompt(P)                 -> P.

with_newline(F) when is_binary(F) -> unicode:characters_to_list(F) ++ "~n";
with_newline(F) when is_atom(F)   -> atom_to_list(F) ++ "~n";
with_newline(F)                   -> F ++ "~n".

%% Remove trailing \n and \r. (string:trim/3 treats "\r\n" as a single
%% grapheme, so it can't simply be given "\r\n" to remove.)
chomp(S) ->
    lists:reverse(lists:dropwhile(fun(C) -> C =:= $\n orelse C =:= $\r end,
                                  lists:reverse(S))).




% -module(elda_io).
% -export([print/1, println/1, println/2, inspect/1, inspect/2,
%         input/1, read_int/1, read_number/1, confirm/1]).

% %% Printing and input helpers for Elda programs. Elda imports these into
% %% every module automatically, so they can be called without a prefix:
% %%
% %%   println("hello")                    hello
% %%   println("~p items", [3])            3 items
% %%   X = inspect(total, 2 * 21)          total: 42      (and X = 42)
% %%   Name = input("Name: ")              reads a line, without the newline
% %%   Age  = read_int("Age: ")            asks again until it gets a whole number
% %%   ok   = case confirm("Continue?") ...  y/yes -> true, n/no -> false
% %%
% %% Input functions return eof when there is no more input (Ctrl-D, closed
% %% stdin, or no terminal at all, e.g. inside a release running as a daemon).

% %% =================================================
% %% OUTPUT
% %% =================================================

% %% Print a term without a newline. Text (printable strings and
% %% binaries) is printed as text; everything else as an Erlang term.
% -spec print(term()) -> ok.
% print(Term) ->
%     io:put_chars(to_text(Term)).

% %% Same as print/1, followed by a newline.
% -spec println(term()) -> ok.
% println(Term) ->
%     io:put_chars([to_text(Term), $\n]).

% %% io:format with a newline appended to the format string.
% -spec println(io:format(), [term()]) -> ok.
% println(Format, Args) ->
%     io:format(with_newline(Format), Args).

% %% Print a term in Erlang syntax (strings in quotes) and return it
% %% unchanged, so it can wrap any expression while debugging.
% -spec inspect(T) -> T.
% inspect(Term) ->
%     io:format("~tp~n", [Term]),
%     Term.

% %% Same as inspect/1, with a label:  "Label: Term".
% -spec inspect(term(), T) -> T.
% inspect(Label, Term) ->
%     io:format("~ts: ~tp~n", [label(Label), Term]),
%     Term.

% %% =================================================
% %% INPUT
% %% =================================================

% %% Show Prompt and read one line. Returns the line without the trailing
% %% newline (\n or \r\n), or eof.
% -spec input(term()) -> string() | eof.
% input(Prompt) ->
%     case io:get_line(prompt(Prompt)) of
%         eof         -> eof;
%         {error, _}  -> eof;
%         Line        -> chomp(unicode:characters_to_list(Line))
%     end.

% %% Read a whole number. Surrounding spaces are allowed. On anything else,
% %% say so and ask again. Returns the integer, or eof.
% -spec read_int(term()) -> integer() | eof.
% read_int(Prompt) ->
%     case input(Prompt) of
%         eof -> eof;
%         Text ->
%             case string:to_integer(string:trim(Text)) of
%                 {Int, []} -> Int;
%                 _ ->
%                     io:put_chars("please enter a whole number\n"),
%                     read_int(Prompt)
%             end
%     end.

% %% Read a number: an integer (42) or a float (3.5). Asks again on
% %% invalid input. Returns the number, or eof.
% -spec read_number(term()) -> number() | eof.
% read_number(Prompt) ->
%     case input(Prompt) of
%         eof -> eof;
%         Text ->
%             case parse_number(string:trim(Text)) of
%                 {ok, N} -> N;
%                 error ->
%                     io:put_chars("please enter a number\n"),
%                     read_number(Prompt)
%             end
%     end.

% %% Ask a yes/no question. Accepts y, yes, n, no in any letter case and
% %% asks again on anything else. End of input counts as no.
% -spec confirm(term()) -> boolean().
% confirm(Prompt) ->
%     case input([prompt(Prompt), " [y/n] "]) of
%         eof -> false;
%         Text ->
%             case string:lowercase(string:trim(Text)) of
%                 A when A =:= "y"; A =:= "yes" -> true;
%                 A when A =:= "n"; A =:= "no"  -> false;
%                 _ ->
%                     io:put_chars("please answer y or n\n"),
%                     confirm(Prompt)
%             end
%     end.

% %% =================================================
% %% Helpers
% %% =================================================

% %% Erlang strings are lists of integers, so [104,105] and "hi" are the
% %% same value. Lists that look like text are printed as text.
% to_text(T) when is_list(T) ->
%     case io_lib:printable_unicode_list(T) of
%         true  -> T;
%         false -> as_term(T)
%     end;
% to_text(T) when is_binary(T) ->
%     case unicode:characters_to_list(T) of
%         L when is_list(L) ->
%             case io_lib:printable_unicode_list(L) of
%                 true  -> L;
%                 false -> as_term(T)
%             end;
%         _NotUtf8 ->
%             io_lib:format("~w", [T])        % raw bytes: <<255>>, not <<"ÿ">>
%     end;
% to_text(T) ->
%     as_term(T).

% as_term(T) ->
%     io_lib:format("~tp", [T]).

% label(L) when is_atom(L)   -> atom_to_list(L);
% label(L) when is_binary(L) -> L;
% label(L) when is_list(L)   ->
%     case io_lib:printable_unicode_list(L) of
%         true  -> L;
%         false -> as_term(L)
%     end;
% label(L) ->
%     as_term(L).

% prompt(P) when is_atom(P) -> atom_to_list(P);
% prompt(P)                 -> P.

% with_newline(F) when is_binary(F) -> unicode:characters_to_list(F) ++ "~n";
% with_newline(F) when is_atom(F)   -> atom_to_list(F) ++ "~n";
% with_newline(F)                   -> F ++ "~n".

% %% Remove trailing \n and \r. (string:trim/3 treats "\r\n" as a single
% %% grapheme, so it can't simply be given "\r\n" to remove.)
% chomp(S) ->
%     lists:reverse(lists:dropwhile(fun(C) -> C =:= $\n orelse C =:= $\r end,
%                                   lists:reverse(S))).

% parse_number(T) ->
%     case string:to_integer(T) of
%         {I, []} -> {ok, I};
%         _ ->
%             case string:to_float(T) of
%                 {F, []} -> {ok, F};
%                 _       -> error
%             end
%     end.