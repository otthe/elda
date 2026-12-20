# Elda - Punctuation-free, opionated Erlang-dialect

- No IF's
- No records -- only maps
- 'and' & 'or' for short-circuits -- no stricts
- 'div' and 'rem' replaced with '//' and '%'
- No macros (for now)
- Easy-to-read syntax

=====

Syntax:
```elixir
module real

integer_division(X, Y) ->
    X // Y

remainder(X, Y) ->
    X % Y

can_login(Age, Name)
    when is_binary(Name) and Age >= 18 ->
        "You are logged in!"
can_login(_, _) ->
    "Sorry you cant log in..."

pub main() ->
    can_login(18, <<"Hello!">>)

pub block() ->
    begin
        X = 2
        Y = 3
        X * Y
    end

# <-- comments must have one whitespace! 

pub what_if(X) ->
    case X
        0 -> nothing
        1 -> something
        2 ->
            begin
                Y = 7
                Z = 19
                sum(Y, Z)
            end
        _ -> everything
    end

pub start() ->
    Pid = spawn(real, worker, ["Hello"])
    io:format("Started worker: ~p~n", [Pid])

worker(Message) ->
    io:format("Worker received: ~s~n", [Message])

pub list_test() ->
   lists:foreach(
        fun(X) -> io:format("~w~n",[X]) end,
        [1,2,3,4])

```


Build
-----

    $ rebar3 compile
