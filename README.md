Elda -- opionated Erlang-dialect
=====

Erlang:
```erlang
-module(user).
-export([register/3]).

%% Multiline
%% comment

%% User registration
register(Name, Age, Email)
  when is_binary(Name) andalso
       is_integer(Age) andalso
       Age >= 18 andalso
       is_binary(Email) ->
    io:format(<<"Saving...">>, []),
    save(Name, Age, Email).
```

Elda:
```erlang
module user

/*
  Multiline 
  comment
*/

// User registration
pub register(Name, Age, Email)
    when is_binary(Name)
    and is_integer(Age)
    and Age >= 18
    and is_binary(Email) ->
        io:format("Saving...", [])
        save(Name, Age, Email).

check(Val) ->
    case Val
        0 -> zero
        1 -> one
        _ -> something
    end.

n2a(0) -> zero
n2a(1) -> one
n2a(_) -> something.

```


Build
-----

    $ rebar3 compile
