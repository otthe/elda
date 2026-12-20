%% elda_shell.erl - minimal REPL template for the ELDA language.
%%
%% Run from a terminal:
%%   erlc elda_shell.erl
%%   erl -noshell -s elda_shell start -s init stop
-module(elda_shell).
-export([start/0, start/1]).

%% ---------------------------------------------------------------------
%% Entry points
%% ---------------------------------------------------------------------

start() ->
    start(#{}).

%% Start with an initial environment (a map of name => value).
start(Env) when is_map(Env) ->
    io:fwrite("ELDA Shell (Erlang/OTP ~s) - type :q to quit\n",
              [erlang:system_info(otp_release)]),
    loop(Env).

%% ---------------------------------------------------------------------
%% Read-Eval-Print loop
%% ---------------------------------------------------------------------

loop(Env) ->
    case io:get_line("elda> ") of
        eof ->
            io:fwrite("~nbye~n");
        {error, Reason} ->
            io:fwrite("input error: ~p~n", [Reason]);
        Line ->
            case string:trim(Line) of
                ""   -> loop(Env);
                ":q" -> io:fwrite("bye~n");
                ":env" ->
                    io:fwrite("~p~n", [Env]),
                    loop(Env);
                Src ->
                    loop(eval_print(Src, Env))
            end
    end.

%% Run one input. Any crash is caught so the shell keeps going,
%% and the old environment is kept when evaluation fails.
eval_print(Src, Env) ->
    try
        Tokens = scan(Src),
        Ast    = parse(Tokens),
        {Value, NewEnv} = eval(Ast, Env),
        io:fwrite("~s~n", [format(Value)]),
        NewEnv
    catch
        throw:{elda_error, Msg} ->
            io:fwrite("error: ~s~n", [Msg]),
            Env;
        Class:Reason:Stack ->
            io:fwrite("*** ~p:~p~n    ~p~n", [Class, Reason, Stack]),
            Env
    end.

%% ---------------------------------------------------------------------
%% Language hooks: replace these with your real lexer, parser and evaluator
%% ---------------------------------------------------------------------

%% Lexer: turn the source string into tokens.
scan(Src) ->
    string:lexemes(Src, " \t").

%% Parser: turn tokens into an AST.
%% Toy syntax:  let x = 5   |   x   |   5
parse(["let", Name, "=", Val]) -> {let_, Name, literal(Val)};
parse([Tok])                   -> literal(Tok);
parse(Toks)                    -> throw({elda_error,
                                    io_lib:format("cannot parse ~p", [Toks])}).

literal(Tok) ->
    case string:to_integer(Tok) of
        {Int, ""} -> {int, Int};
        _         -> {var, Tok}
    end.

%% Evaluator: returns {Value, NewEnv}.
eval({int, N}, Env) ->
    {N, Env};
eval({var, Name}, Env) ->
    case maps:find(Name, Env) of
        {ok, V} -> {V, Env};
        error   -> throw({elda_error, "unbound variable " ++ Name})
    end;
eval({let_, Name, Expr}, Env) ->
    {V, Env1} = eval(Expr, Env),
    {V, Env1#{Name => V}}.

%% Printer: turn a value into text.
format(V) ->
    io_lib:format("~p", [V]).