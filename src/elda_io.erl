-module(elda_io).
-export([print/1, println/1, println/2, inspect/1, inspect/2]).

%% Printing helpers for Elda programs. Elda imports these into every
%% module automatically, so they can be called without a prefix:
%%
%%   println("hello")              hello
%%   println(42)                   42
%%   println("~p items", [3])      3 items
%%   X = inspect(total, 2 * 21)    total: 42     (and X = 42)

%% Print a term without a newline. Text (printable strings and
%% binaries) is printed as text; everything else as an Erlang term.
-spec print(term()) -> ok.
print(Term) ->
    io:put_chars(to_text(Term)).

%% Same as print/1, followed by a newline.
-spec println(term()) -> ok.
println(Term) ->
    io:put_chars([to_text(Term), $\n]).

%% io:format with a newline appended to the format string.
-spec println(io:format(), [term()]) -> ok.
println(Format, Args) ->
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

with_newline(F) when is_binary(F) -> unicode:characters_to_list(F) ++ "~n";
with_newline(F) when is_atom(F)   -> atom_to_list(F) ++ "~n";
with_newline(F)                   -> F ++ "~n".