%% SPDX-License-Identifier: Apache-2.0
-module(nqon).
-export([parse/1, main/0]).

is_ws(C) -> C =:= $\s orelse C =:= $\t orelse C =:= $\n orelse C =:= $\r.
is_bare_stop(C) -> C =< 32 orelse C =:= 127 orelse lists:member(C, [$", $\\, $,, $=, ${, $}, $[, $]]).

skip([$/, $/ | T]) -> skip(lists:dropwhile(fun(C) -> C =/= $\n end, T));
skip([C | T]) -> case is_ws(C) of true -> skip(T); false -> [C | T] end;
skip([]) -> [].

parse_str([$" | T]) -> parse_str_acc(T, []).
parse_str_acc([$" | T], Acc) -> {lists:reverse(Acc), T};
parse_str_acc([$\\, E | T], Acc) -> parse_str_acc(T, [E | Acc]);
parse_str_acc([C | T], Acc) -> parse_str_acc(T, [C | Acc]).

parse_key([$" | _] = S) -> parse_str(S);
parse_key(S) -> lists:splitwith(fun(C) -> (C >= $A andalso C =< $Z) orelse (C >= $a andalso C =< $z) orelse (C >= $0 andalso C =< $9) orelse C =:= $_ orelse C =:= $- end, S).

parse_entries(Exp, S) -> parse_entries_acc(Exp, skip(S), #{}).
parse_entries_acc(false, [], M) -> {M, []};
parse_entries_acc(true, [$} | T], M) -> {M, T};
parse_entries_acc(Exp, S, M) ->
    {K, R1} = parse_key(S),
    R2 = skip(R1),
    {V, R3} = case R2 of
        [$= | Rest] -> parse_val(Rest);
        [${ | Rest] -> parse_entries(true, Rest)
    end,
    case maps:is_key(K, M) of
        true -> erlang:error({duplicate_key, K});
        false -> ok
    end,
    R4 = case skip(R3) of [$, | Rest2] -> Rest2; Rest2 -> Rest2 end,
    parse_entries_acc(Exp, skip(R4), maps:put(list_to_binary(K), V, M)).

parse_arr([$[ | T]) -> parse_arr_acc(skip(T), []).
parse_arr_acc([$] | T], Acc) -> {lists:reverse(Acc), T};
parse_arr_acc(S, Acc) ->
    {V, R1} = parse_val(S),
    R2 = case skip(R1) of [$, | Rest] -> Rest; Rest -> Rest end,
    parse_arr_acc(skip(R2), [V | Acc]).

parse_val(S) ->
    case skip(S) of
        [$" | _] = S1 -> {Str, R} = parse_str(S1), {list_to_binary(Str), R};
        [${ | Rest] -> parse_entries(true, Rest);
        [$[ | _] = S1 -> parse_arr(S1);
        S1 ->
            {Tok, R} = lists:splitwith(fun(C) -> not is_bare_stop(C) end, S1),
            Val = case Tok of
                "true" -> true;
                "false" -> false;
                "null" -> null;
                _ -> list_to_binary(Tok)
            end,
            {Val, R}
    end.

parse(Bin) when is_binary(Bin) -> parse(binary_to_list(Bin));
parse(S) ->
    case skip(S) of
        [${ | Rest] -> {M, _} = parse_entries(true, Rest), M;
        S1 -> {M, _} = parse_entries(false, S1), M
    end.

main() ->
    {ok, Bin} = file:read_file("examples/project-latest.nqon"),
    Doc = parse(Bin),
    <<"demo">> = maps:get(<<"name">>, Doc),
    <<">">> = maps:get(<<"version">>, Doc),
    true = maps:get(<<"private">>, Doc),
    io:format("ERLANG_BINDINGS_OK~n"),
    init:stop().
