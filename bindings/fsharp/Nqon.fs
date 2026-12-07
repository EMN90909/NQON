// SPDX-License-Identifier: Apache-2.0
module Noqeri.Nqon

open System
open System.Collections.Generic
open System.Text
open System.Text.RegularExpressions

type NqonValue =
    | Null
    | Bool of bool
    | Number of float
    | Str of string
    | Arr of NqonValue list
    | Obj of Map<string, NqonValue>

exception NqonError of string

let private numRx = Regex(@"^-?(?:0|[1-9]\d*)(?:\.\d+)?(?:[eE][+-]?\d+)?$", RegexOptions.Compiled)

let private isBareStop (c: char) (nxt: char) =
    let u = int c
    u <= 0x20 || u = 0x7f || c = '"' || c = '\\' || c = ',' || c = '=' || c = '{' || c = '}' || c = '[' || c = ']' || (c = '/' && (nxt = '/' || nxt = '*'))

let parse (s: string) : NqonValue =
    let mutable i = 0
    let mutable depth = 0
    let n = s.Length

    let skipTrivia () =
        let mutable cont = true
        while cont && i < n do
            let c = s.[i]
            if c = ' ' || c = '\t' || c = '\n' || c = '\r' || c = '\v' || c = '\f' then i <- i + 1
            elif c = '/' && i + 1 < n then
                if s.[i + 1] = '/' then
                    i <- i + 2
                    while i < n && s.[i] <> '\n' do i <- i + 1
                elif s.[i + 1] = '*' then
                    i <- i + 2
                    let mutable closed = false
                    while not closed && i + 1 < n do
                        if s.[i] = '*' && s.[i + 1] = '/' then i <- i + 2; closed <- true
                        else i <- i + 1
                    if not closed then raise (NqonError "unterminated block comment")
                else cont <- false
            else cont <- false

    let parseString () =
        i <- i + 1
        let sb = StringBuilder()
        let mutable doneStr = false
        while not doneStr && i < n do
            let c = s.[i]
            i <- i + 1
            if c = '"' then doneStr <- true
            elif int c < 0x20 then raise (NqonError "control char")
            elif c = '\\' then
                if i >= n then raise (NqonError "unterminated escape")
                let e = s.[i]
                i <- i + 1
                match e with
                | '"' -> sb.Append('"') |> ignore
                | '\\' -> sb.Append('\\') |> ignore
                | '/' -> sb.Append('/') |> ignore
                | 'b' -> sb.Append('\b') |> ignore
                | 'f' -> sb.Append('\f') |> ignore
                | 'n' -> sb.Append('\n') |> ignore
                | 'r' -> sb.Append('\r') |> ignore
                | 't' -> sb.Append('\t') |> ignore
                | 'u' ->
                    let cp = Convert.ToInt32(s.Substring(i, 4), 16)
                    i <- i + 4
                    sb.Append(char cp) |> ignore
                | _ -> raise (NqonError "invalid escape")
            else sb.Append(c) |> ignore
        if not doneStr then raise (NqonError "unterminated string")
        sb.ToString()

    let parseKey () =
        if s.[i] = '"' then parseString()
        else
            let start = i
            let f = s.[i]
            if not ((f >= 'A' && f <= 'Z') || (f >= 'a' && f <= 'z') || f = '_') then raise (NqonError "expected key")
            i <- i + 1
            while i < n && ((s.[i] >= 'A' && s.[i] <= 'Z') || (s.[i] >= 'a' && s.[i] <= 'z') || (s.[i] >= '0' && s.[i] <= '9') || s.[i] = '_' || s.[i] = '-') do
                i <- i + 1
            s.Substring(start, i - start)

    let rec parseEntries (exp: bool) =
        depth <- depth + 1
        if depth > 32 then raise (NqonError "max depth")
        let dict = Dictionary<string, NqonValue>()
        let mutable loop = true
        while loop do
            skipTrivia()
            if not exp && i >= n then loop <- false
            elif exp && i < n && s.[i] = '}' then
                i <- i + 1
                loop <- false
            elif i >= n then raise (NqonError "expected '}'")
            else
                let k = parseKey()
                skipTrivia()
                if i >= n then raise (NqonError "expected '=' or '{'")
                let v =
                    if s.[i] = '=' then
                        i <- i + 1
                        parseValue()
                    elif s.[i] = '{' then
                        i <- i + 1
                        parseEntries true
                    else raise (NqonError "expected '=' or '{'")
                if dict.ContainsKey(k) then raise (NqonError "duplicate key")
                dict.[k] <- v
                let before = i
                skipTrivia()
                if i < n && s.[i] = ',' then i <- i + 1
                elif not exp && i >= n then loop <- false
                elif exp && i < n && s.[i] = '}' then
                    i <- i + 1
                    loop <- false
                elif i >= n || i = before then raise (NqonError "expected separator")
        depth <- depth - 1
        let m = dict |> Seq.map (fun kv -> kv.Key, kv.Value) |> Map.ofSeq
        Obj m

    and parseArray () =
        depth <- depth + 1
        if depth > 32 then raise (NqonError "max depth")
        i <- i + 1
        let items = ResizeArray<NqonValue>()
        let mutable loop = true
        while loop do
            skipTrivia()
            if i < n && s.[i] = ']' then
                i <- i + 1
                loop <- false
            elif i >= n then raise (NqonError "expected ']'")
            else
                items.Add(parseValue())
                let before = i
                skipTrivia()
                if i < n && s.[i] = ',' then i <- i + 1
                elif i < n && s.[i] = ']' then
                    i <- i + 1
                    loop <- false
                elif i >= n || i = before then raise (NqonError "expected separator")
        depth <- depth - 1
        Arr (List.ofSeq items)

    and parseValue () =
        skipTrivia()
        if i >= n then raise (NqonError "expected value")
        match s.[i] with
        | '"' -> Str (parseString())
        | '{' -> i <- i + 1; parseEntries true
        | '[' -> parseArray()
        | _ ->
            let start = i
            while i < n && not (isBareStop s.[i] (if i + 1 < n then s.[i + 1] else '\000')) do i <- i + 1
            if i = start then raise (NqonError "expected value")
            let tok = s.Substring(start, i - start)
            match tok with
            | "true" -> Bool true
            | "false" -> Bool false
            | "null" -> Null
            | _ when numRx.IsMatch(tok) -> Number (float tok)
            | _ -> Str tok

    skipTrivia()
    let res = if i < n && s.[i] = '{' then i <- i + 1; parseEntries true else parseEntries false
    skipTrivia()
    if i <> n then raise (NqonError "trailing input")
    res
