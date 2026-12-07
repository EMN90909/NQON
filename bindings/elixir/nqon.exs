# SPDX-License-Identifier: Apache-2.0
defmodule NQON do
  def parse(text) when is_binary(text) do
    {doc, _} = do_parse(String.trim_leading(text))
    doc
  end

  defp do_parse("{" <> rest), do: parse_entries(rest, true, %{})
  defp do_parse(s), do: parse_entries(s, false, %{})

  defp skip(<<"//", rest::binary>>), do: rest |> String.split("\n", parts: 2) |> List.last("") |> skip()
  defp skip(<<c, rest::binary>>) when c in [?\s, ?\t, ?\n, ?\r], do: skip(rest)
  defp skip(s), do: s

  defp parse_str(<<"\"", rest::binary>>), do: take_str(rest, [])
  defp take_str(<<"\"", rest::binary>>, acc), do: {acc |> Enum.reverse() |> IO.iodata_to_binary(), rest}
  defp take_str(<<"\\", c, rest::binary>>, acc), do: take_str(rest, [c | acc])
  defp take_str(<<c, rest::binary>>, acc), do: take_str(rest, [c | acc])

  defp parse_key(<<"\"", _::binary>> = s), do: parse_str(s)
  defp parse_key(s), do: take_key(s, [])
  defp take_key(<<c, rest::binary>>, acc) when c in ?A..?Z or c in ?a..?z or c in ?0..?9 or c in [?_, ?-], do: take_key(rest, [c | acc])
  defp take_key(rest, acc), do: {acc |> Enum.reverse() |> IO.iodata_to_binary(), rest}

  defp parse_entries(s, exp, acc) do
    case skip(s) do
      "" when not exp -> {acc, ""}
      <<"}" , rest::binary>> when exp -> {acc, rest}
      s1 ->
        {k, r1} = parse_key(s1)
        {v, r2} = case skip(r1) do
          <<"=", rest::binary>> -> parse_val(rest)
          <<"{", rest::binary>> -> parse_entries(rest, true, %{})
        end
        if Map.has_key?(acc, k), do: raise("duplicate key: #{k}")
        r3 = case skip(r2) do <<",", rest::binary>> -> rest; rest -> rest end
        parse_entries(r3, exp, Map.put(acc, k, v))
    end
  end

  defp parse_arr(<<"[", rest::binary>>), do: do_arr(rest, [])
  defp do_arr(s, acc) do
    case skip(s) do
      <<"]", rest::binary>> -> {Enum.reverse(acc), rest}
      s1 ->
        {v, r1} = parse_val(s1)
        r2 = case skip(r1) do <<",", rest::binary>> -> rest; rest -> rest end
        do_arr(r2, [v | acc])
    end
  end

  defp parse_val(s) do
    case skip(s) do
      <<"\"", _::binary>> = s1 -> parse_str(s1)
      <<"{", rest::binary>> -> parse_entries(rest, true, %{})
      <<"[", _::binary>> = s1 -> parse_arr(s1)
      s1 ->
        {tok, rest} = take_bare(s1, [])
        val = case tok do
          "true" -> true
          "false" -> false
          "null" -> nil
          _ -> tok
        end
        {val, rest}
    end
  end

  defp take_bare(<<c, rest::binary>>, acc) when c > 32 and c != 127 and c not in [?", ?\\, ?,, ?=, ?{, ?}, ?[, ?]], do: take_bare(rest, [c | acc])
  defp take_bare(rest, acc), do: {acc |> Enum.reverse() |> IO.iodata_to_binary(), rest}
end

doc = File.read!("examples/project-latest.nqon") |> NQON.parse()
true = doc["name"] == "demo" and doc["version"] == ">" and doc["private"] == true
true = doc["packages"]["forge"] == ">"
IO.puts("ELIXIR_BINDINGS_OK")
