Erlang that is easy to read:
```
module user

pub register(Name, Age, Email)
    when is_binary(Name)
    and is_integer(Age)
    and Age >= 18
    and is_binary(Email) ->
        save(Name, Age, Email).
```