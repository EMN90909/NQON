-- SPDX-License-Identifier: Apache-2.0
module Main where

import Data.Char (isAlpha, isAlphaNum, isDigit, isSpace)
import qualified Data.Map.Strict as Map

data NqonValue
  = NqNull
  | NqBool Bool
  | NqNum Double
  | NqStr String
  | NqArr [NqonValue]
  | NqObj (Map.Map String NqonValue)
  deriving (Show, Eq)

skipTrivia :: String -> String
skipTrivia [] = []
skipTrivia ('/':'/':xs) = skipTrivia (dropWhile (/= '\n') xs)
skipTrivia ('/':'*':xs) = skipTrivia (dropBlock xs)
  where
    dropBlock ('*':'/':rest) = rest
    dropBlock (_:rest) = dropBlock rest
    dropBlock [] = error "unterminated block comment"
skipTrivia (x:xs) | isSpace x = skipTrivia xs
skipTrivia s = s

isBareStop :: Char -> Bool
isBareStop c = c <= ' ' || c `elem` "\"\\,={}[]"

parseStr :: String -> (String, String)
parseStr ('"':xs) = go xs ""
  where
    go [] _ = error "unterminated string"
    go ('"':rest) acc = (reverse acc, rest)
    go ('\\':e:rest) acc =
      let ch = case e of { 'n' -> '\n'; 'r' -> '\r'; 't' -> '\t'; _ -> e }
      in go rest (ch : acc)
    go (c:rest) acc = go rest (c : acc)
parseStr _ = error "expected string"

parseKey :: String -> (String, String)
parseKey s@('"':_) = parseStr s
parseKey (c:cs) | isAlpha c || c == '_' =
  let (restKey, remStr) = span (\x -> isAlphaNum x || x == '_' || x == '-') cs
  in (c : restKey, remStr)
parseKey _ = error "expected key"

parseEntries :: Bool -> String -> (NqonValue, String)
parseEntries expBraces s = go (skipTrivia s) Map.empty
  where
    go str m = case skipTrivia str of
      [] | not expBraces -> (NqObj m, [])
      ('}':rest) | expBraces -> (NqObj m, rest)
      str' ->
        let (k, r1) = parseKey str'
            r2 = skipTrivia r1
            (v, r3) = case r2 of
              ('=':rest) -> parseValue rest
              ('{':rest) -> parseEntries True rest
              _ -> error "expected '=' or '{'"
            m' = if Map.member k m then error "duplicate key" else Map.insert k v m
            r4 = case skipTrivia r3 of { (',':rest) -> rest; rest -> rest }
        in go r4 m'

parseArr :: String -> (NqonValue, String)
parseArr ('[':xs) = go xs []
  where
    go str acc = case skipTrivia str of
      (']':rest) -> (NqArr (reverse acc), rest)
      str' ->
        let (v, r1) = parseValue str'
            r2 = case skipTrivia r1 of { (',':rest) -> rest; rest -> rest }
        in go r2 (v : acc)
parseArr _ = error "expected '['"

parseValue :: String -> (NqonValue, String)
parseValue s = case skipTrivia s of
  ('"':_) -> let (str, r) = parseStr (skipTrivia s) in (NqStr str, r)
  ('{':rest) -> parseEntries True rest
  s'@('[':_) -> parseArr s'
  s' ->
    let (tok, rest) = break isBareStop s'
        val = case tok of
          "true" -> NqBool True
          "false" -> NqBool False
          "null" -> NqNull
          _ | all isDigit tok && not (null tok) -> NqNum (read tok)
          _ -> NqStr tok
    in (val, rest)

parseNqon :: String -> NqonValue
parseNqon s = case skipTrivia s of
  ('{':rest) -> fst (parseEntries True rest)
  s' -> fst (parseEntries False s')

main :: IO ()
main = do
  txt <- readFile "examples/project-latest.nqon"
  case parseNqon txt of
    NqObj m -> do
      if Map.lookup "name" m == Just (NqStr "demo")
         && Map.lookup "version" m == Just (NqStr ">")
         && Map.lookup "private" m == Just (NqBool True)
        then putStrLn "HASKELL_BINDINGS_OK"
        else error "Haskell mismatch"
    _ -> error "expected object"
