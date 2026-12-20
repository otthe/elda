# Elda - Punctuation-free, opionated Erlang-dialect

- No IF's
- No records -- only maps
- 'and' & 'or' for short-circuits -- no stricts
- 'div' and 'rem' replaced with '//' and '%'
- No macros (for now)
- Easy-to-read syntax



hangman.elda
```elixir
module hangman

pub start() ->
    case confirm("Start a new game?")
        true    -> ask_letter(new_game(readfile("notes/words.txt")))
        _       -> exit
    end

readfile(FileName) ->
    {ok, Bin} = file:read_file(FileName)
    string:tokens(binary_to_list(Bin), "\n")

new_game(Words) ->
    Word = unicode:characters_to_list(lists:nth(rand:uniform(length(Words)), Words))
    {Word, [], 4, lists:duplicate(length(Word), "_")}

validate(Char, {_, GuessedLetters, _, _}=State) when Char >= $a and Char <= $z ->
    case lists:member(Char, GuessedLetters)
        true ->
            println("Letter already guessed")
            ask_letter(State)
        false ->
            Char
    end
validate(Char, State) ->
    println("Invalid letter: (~w).", [Char])
    ask_letter(State)

ask_letter({Word, GuessedLetters, GuessesLeft, MyGuess}) when Word == MyGuess ->
    println("You guessed the word: (~s). 
        It took you: (~p) guesses. You had (~p) tries left.", [Word, length(GuessedLetters), GuessesLeft])
    start()
ask_letter({Word, _GuessedLetters, 0, MyGuess}) ->
    println("You lost the game! Your answer was: (~s) and the correct answer was: (~s)", [MyGuess, Word])
    start()
ask_letter({Word, GuessedLetters, GuessesLeft1, MyGuess1}=State) ->
    Char = validate(hd(string:lowercase(input("Guess a letter: "))), State)
    MyGuess2 = 
        [
            case C == Char
                true  -> C
                false -> M
            end 
            || {C, M} <- lists:zip(Word, MyGuess1)
        ]
    GuessesLeft2 = 
        case MyGuess1 == MyGuess2
            true -> GuessesLeft1-1
            _ -> GuessesLeft1
        end
    println("Guess: (~s)", [MyGuess2])
    println("Guesses left: (~p)", [GuessesLeft2])
    ask_letter({Word, [Char | GuessedLetters], GuessesLeft2, MyGuess2})
```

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
    println("Started worker: ~p~n", [Pid])

worker(Message) ->
    println("Worker received: ~s~n", [Message])

pub list_test() ->
   lists:foreach(
        fun(X) -> io:format("~w~n",[X]) end,
        [1,2,3,4])

```


Build
-----

    $ rebar3 compile
