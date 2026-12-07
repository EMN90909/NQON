(* SPDX-License-Identifier: Apache-2.0 *)
type nqon_value =
  | Null
  | Bool of bool
  | Number of float
  | Str of string
  | Arr of nqon_value list
  | Obj of (string * nqon_value) list

exception Nqon_error of string

let is_ws c = c = ' ' || c = '\t' || c = '\n' || c = '\r'
let is_bare_stop c =
  Char.code c <= 0x20 || Char.code c = 0x7f ||
  c = '"' || c = '\\' || c = ',' || c = '=' || c = '{' || c = '}' || c = '[' || c = ']'

let parse s =
  let n = String.length s in
  let i = ref 0 in
  let rec skip () =
    while !i < n && is_ws s.[!i] do incr i done;
    if !i + 1 < n && s.[!i] = '/' && s.[!i + 1] = '/' then begin
      i := !i + 2;
      while !i < n && s.[!i] <> '\n' do incr i done;
      skip ()
    end
  in
  let parse_str () =
    incr i;
    let buf = Buffer.create 16 in
    let done_ = ref false in
    while not !done_ && !i < n do
      let c = s.[!i] in incr i;
      if c = '"' then done_ := true
      else if c = '\\' then (Buffer.add_char buf s.[!i]; incr i)
      else Buffer.add_char buf c
    done;
    if not !done_ then raise (Nqon_error "unterminated string");
    Buffer.contents buf
  in
  let parse_key () =
    if s.[!i] = '"' then parse_str ()
    else
      let start = !i in
      while !i < n && (let c = s.[!i] in (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c = '_' || c = '-') do incr i done;
      String.sub s start (!i - start)
  in
  let rec parse_entries exp =
    let acc = ref [] in
    let loop = ref true in
    while !loop do
      skip ();
      if not exp && !i >= n then loop := false
      else if exp && !i < n && s.[!i] = '}' then (incr i; loop := false)
      else begin
        let k = parse_key () in
        skip ();
        let v =
          if s.[!i] = '=' then (incr i; parse_val ())
          else if s.[!i] = '{' then (incr i; parse_entries true)
          else raise (Nqon_error "expected '=' or '{'")
        in
        if List.mem_assoc k !acc then raise (Nqon_error ("duplicate key: " ^ k));
        acc := (k, v) :: !acc;
        skip ();
        if !i < n && s.[!i] = ',' then incr i
      end
    done;
    Obj (List.rev !acc)
  and parse_arr () =
    incr i;
    let acc = ref [] in
    let loop = ref true in
    while !loop do
      skip ();
      if !i < n && s.[!i] = ']' then (incr i; loop := false)
      else begin
        acc := parse_val () :: !acc;
        skip ();
        if !i < n && s.[!i] = ',' then incr i
      end
    done;
    Arr (List.rev !acc)
  and parse_val () =
    skip ();
    match s.[!i] with
    | '"' -> Str (parse_str ())
    | '{' -> incr i; parse_entries true
    | '[' -> parse_arr ()
    | _ ->
      let start = !i in
      while !i < n && not (is_bare_stop s.[!i]) do incr i done;
      let tok = String.sub s start (!i - start) in
      match tok with
      | "true" -> Bool true
      | "false" -> Bool false
      | "null" -> Null
      | _ -> Str tok
  in
  skip ();
  if !i < n && s.[!i] = '{' then (incr i; parse_entries true) else parse_entries false

let () =
  let ic = open_in "examples/project-latest.nqon" in
  let len = in_channel_length ic in
  let s = really_input_string ic len in
  close_in ic;
  match parse s with
  | Obj m ->
    if List.assoc "name" m = Str "demo" && List.assoc "version" m = Str ">" && List.assoc "private" m = Bool true then
      print_endline "OCAML_BINDINGS_OK"
    else failwith "OCaml mismatch"
  | _ -> failwith "expected Obj"
