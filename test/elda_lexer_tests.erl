-module(elda_lexer_tests).
-include_lib("eunit/include/eunit.hrl").

%% Every function whose name ends in _test is run by `rebar3 eunit`.

%% The simplest kind: source text in, expected tokens out.

empty_file_test() ->
    ?assertEqual({ok, [{eof, 1}]}, elda_lexer:scan("")).

keyword_and_atom_test() ->
    ?assertEqual({ok, [{module, 1}, {atom, 1, hello}, {eof, 1}]},
                 elda_lexer:scan("module hello")).

keyword_inside_a_longer_name_test() ->
    ?assertEqual({ok, [{atom, 1, public}, {eof, 1}]},
                 elda_lexer:scan("public")).

variable_test() ->
    ?assertEqual({ok, [{var, 1, 'HelloVar'}, {eof, 1}]},
                 elda_lexer:scan("HelloVar")).

string_keeps_special_letters_test() ->
    ?assertEqual({ok, [{string, 1, "helloää"}, {eof, 1}]},
                 elda_lexer:scan("\"helloää\"")).

%% Edge cases: the dot can belong to a number or end a function.

integer_before_dot_test() ->
    ?assertEqual({ok, [{integer, 1, 42}, {'.', 1}, {eof, 1}]},
                 elda_lexer:scan("42.")).

float_before_dot_test() ->
    ?assertEqual({ok, [{float, 1, 3.14}, {'.', 1}, {eof, 1}]},
                 elda_lexer:scan("3.14.")).

%% Line numbers: comments disappear, but their lines still count.

line_comment_test() ->
    ?assertEqual({ok, [{newline, 1}, {atom, 2, a}, {eof, 2}]},
                 elda_lexer:scan("// comment\na")).

block_comment_counts_lines_test() ->
    ?assertEqual({ok, [{atom, 3, a}, {eof, 3}]},
                 elda_lexer:scan("/* one\ntwo\n*/ a")).

%% Broken input: check that you get the right error on the right line.

unterminated_string_test() ->
    ?assertEqual({error, {2, unterminated_string}},
                 elda_lexer:scan("a\n\"oops")).

unexpected_character_test() ->
    ?assertEqual({error, {1, {unexpected_char, $?}}},
                 elda_lexer:scan("?")).