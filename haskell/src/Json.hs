-- | Just enough JSON to need no package beyond @base@: a value, a parser
-- that reports the line of an error, and output in two layouts.
module Json
  ( JSON (..)
  , parseJson
  , encode
  , pretty
  ) where

import Data.Char (chr, isControl, isDigit, isHexDigit, isSpace, ord)
import Data.List (intercalate)
import Numeric (readHex, showHex)

data JSON
  = Null
  | Bool Bool
  | Number Double
  | String String
  | Array [JSON]
  | Object [(String, JSON)]
    -- ^ fields in the order of the text; a key that comes twice is an error
  deriving (Eq, Show)

-- | Parses a JSON text. An error is the line it is on and a message.
parseJson :: String -> Either (Int, String) JSON
parseJson text = do
  (v, rest) <- value (skip (1, text))
  case rest of
    (_, []) -> Right v
    (n, c : _) -> Left (n, "unexpected " ++ show c ++ " after the end of the JSON value")

-- the line number and the rest of the text
type Input = (Int, String)
type Parser a = Input -> Either (Int, String) (a, Input)

skip :: Input -> Input
skip (n, c : cs)
  | c == '\n' = skip (n + 1, cs)
  | isSpace c = skip (n, cs)
skip i = i

value :: Parser JSON
value i@(n, s) = case s of
  '{' : cs -> object (skip (n, cs))
  '[' : cs -> array (skip (n, cs))
  '"' : cs -> fmap (\(str, r) -> (String str, skip r)) (string (n, cs))
  't' : 'r' : 'u' : 'e' : cs -> Right (Bool True, skip (n, cs))
  'f' : 'a' : 'l' : 's' : 'e' : cs -> Right (Bool False, skip (n, cs))
  'n' : 'u' : 'l' : 'l' : cs -> Right (Null, skip (n, cs))
  c : _ | c == '-' || isDigit c -> number i
  [] -> Left (n, "the text ends where a value should be")
  c : _ -> Left (n, "unexpected " ++ show c ++ " where a value should be")

object :: Parser JSON
object (n, '}' : cs) = Right (Object [], skip (n, cs))
object i = go [] i
  where
    go acc (n, '"' : cs) = do
      (key, r) <- string (n, cs)
      case skip r of
        (m, ':' : rest) -> do
          (v, r') <- value (skip (m, rest))
          let acc' = (key, v) : acc
          if key `elem` map fst acc
            then Left (n, "the key " ++ show key ++ " comes twice")
            else case r' of
              (k, ',' : more) -> go acc' (skip (k, more))
              (k, '}' : more) -> Right (Object (reverse acc'), skip (k, more))
              (k, _) -> Left (k, "expected ',' or '}' after a value in an object")
        (m, _) -> Left (m, "expected ':' after the key " ++ show key)
    go _ (n, _) = Left (n, "expected a key in double quotes")

array :: Parser JSON
array (n, ']' : cs) = Right (Array [], skip (n, cs))
array i = go [] i
  where
    go acc inp = do
      (v, r) <- value inp
      case r of
        (k, ',' : more) -> go (v : acc) (skip (k, more))
        (k, ']' : more) -> Right (Array (reverse (v : acc)), skip (k, more))
        (k, _) -> Left (k, "expected ',' or ']' after a value in a list")

-- after the opening quote
string :: Parser String
string = go []
  where
    go acc (n, s) = case s of
      '"' : cs -> Right (reverse acc, (n, cs))
      '\\' : c : cs | Just e <- lookup c escapes -> go (e : acc) (n, cs)
      '\\' : 'u' : a : b : c : d : cs | all isHexDigit [a, b, c, d] ->
        let hi = hex [a, b, c, d]
        in case cs of
             '\\' : 'u' : e : f : g : h : more
               | hi >= 0xD800, hi < 0xDC00, all isHexDigit [e, f, g, h]
               , let lo = hex [e, f, g, h], lo >= 0xDC00, lo < 0xE000 ->
                   go (chr (0x10000 + (hi - 0xD800) * 0x400 + (lo - 0xDC00)) : acc) (n, more)
             _ -> go (chr hi : acc) (n, cs)
      '\\' : _ -> Left (n, "unknown escape in a string")
      c : _ | c == '\n' || isControl c -> Left (n, "a line break or control character inside a string")
      c : cs -> go (c : acc) (n, cs)
      [] -> Left (n, "a string without its closing quote")
    escapes = [('"', '"'), ('\\', '\\'), ('/', '/'), ('b', '\b'), ('f', '\f'), ('n', '\n'), ('r', '\r'), ('t', '\t')]
    hex = fst . head . readHex

number :: Parser JSON
number (n, s) =
  let (sign, s1) = case s of '-' : r -> ("-", r); _ -> ("", s)
      (int, s2) = span isDigit s1
      (frac, s3) = case s2 of
        '.' : r | (ds@(_ : _), r') <- span isDigit r -> ('.' : ds, r')
        _ -> ("", s2)
      (ex, s4) = case s3 of
        e : r | e `elem` "eE" ->
          let (sg, r') = case r of c : r'' | c `elem` "+-" -> ([c], r''); _ -> ("", r)
              (ds, r'') = span isDigit r'
          in if null ds then ("", s3) else ('e' : filter (/= '+') sg ++ ds, r'')
        _ -> ("", s3)
  in if null int || (length int > 1 && head int == '0')
       then Left (n, "a number that is not written as JSON")
       else Right (Number (read (sign ++ int ++ (if null frac then "" else frac) ++ ex ++ "")), skip (n, s4))

-- | On one line.
encode :: JSON -> String
encode json = case json of
  Object fields -> "{" ++ intercalate "," [quote k ++ ":" ++ encode v | (k, v) <- fields] ++ "}"
  Array xs -> "[" ++ intercalate "," (map encode xs) ++ "]"
  _ -> scalar json

-- | Indented, with lists and objects that hold no lists of objects on one
-- line if that line is short.
pretty :: JSON -> String
pretty = (++ "\n") . go ""
  where
    go indent v
      | not (nested v) && length indent + length (flat v) <= 100 = flat v
      | otherwise = case v of
          Array xs -> "[\n" ++ intercalate ",\n" [inner ++ go inner x | x <- xs] ++ "\n" ++ indent ++ "]"
          Object fs -> "{\n" ++ intercalate ",\n" [inner ++ quote k ++ ": " ++ go inner x | (k, x) <- fs] ++ "\n" ++ indent ++ "}"
          _ -> flat v
      where inner = indent ++ "  "
    flat v = case v of
      Object fields -> "{" ++ intercalate ", " [quote k ++ ": " ++ flat x | (k, x) <- fields] ++ "}"
      Array xs -> "[" ++ intercalate ", " (map flat xs) ++ "]"
      _ -> scalar v
    nested v = case v of
      Array xs -> any isStructure xs
      Object fs -> any (deep . snd) fs
      _ -> False
    isStructure x = case x of Array _ -> True; Object _ -> True; _ -> False
    deep x = case x of Array xs -> any isStructure xs; Object _ -> True; _ -> False

scalar :: JSON -> String
scalar json = case json of
  Null -> "null"
  Bool b -> if b then "true" else "false"
  Number d
    | d == fromIntegral (round d :: Integer) && abs d < 1e15 -> show (round d :: Integer)
    | otherwise -> show d
  String s -> quote s
  _ -> encode json

quote :: String -> String
quote s = "\"" ++ concatMap esc s ++ "\""
  where
    esc '"' = "\\\""
    esc '\\' = "\\\\"
    esc '\n' = "\\n"
    esc '\r' = "\\r"
    esc '\t' = "\\t"
    esc '\b' = "\\b"
    esc '\f' = "\\f"
    esc c
      | isControl c = let h = showHex (ord c) "" in "\\u" ++ replicate (4 - length h) '0' ++ h
      | otherwise = [c]
