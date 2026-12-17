Elda -- opionated Erlang-dialect
=====

Erlang:
```erlang
-module(user).
-export([register/3]).

%% User registration
register(Name, Age, Email) 
              when is_binary(Name)
              andalso is_integer(Age)
              andalso Age >= 18
              andalso is_binary(Email) ->
        io:format("Saving...", []),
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

```


Build
-----

    $ rebar3 compile
