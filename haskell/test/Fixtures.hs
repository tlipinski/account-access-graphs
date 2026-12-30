-- | Example graphs and exhaustive graph enumerations used by the test suite.
module Fixtures where

import AccountAccessGraphs
import Data.List (subsequences)

-- * Small realistic example, in the shape the Java front end generated
--   (string vertices, character colours).
--
--   Credentials: pwd_mail, pwd_bank, phone, passport
--   Accounts:    mail, bank
--
--   pwd_mail  --a--> mail          (login to mail with its password)
--   pwd_bank  --a--> bank  \       (login to bank needs password AND phone:
--   phone     --a--> bank  /        two edges of the same colour)
--   mail      --r--> bank          (recovery of bank via e-mail)
--   passport  --p--> bank          (in-person recovery with passport)

bankGraph :: Graph String Char
bankGraph = G (verticesFromStrings bankVertexNames) bankEdges bankColors

bankVertexNames :: [String]
bankVertexNames = ["pwd_mail", "pwd_bank", "phone", "passport", "mail", "bank"]

bankCredentials :: [Vertex String]
bankCredentials = verticesFromStrings ["pwd_mail", "pwd_bank", "phone", "passport"]

bankEdges :: [Edge String Char]
bankEdges = edgesFromStrings
  [ ("pwd_mail", "mail", 'a')
  , ("pwd_bank", "bank", 'a')
  , ("phone", "bank", 'a')
  , ("mail", "bank", 'r')
  , ("passport", "bank", 'p')
  ]

bankColors :: [Color Char]
bankColors = [C 'a', C 'r', C 'p']

-- | The recovery edges (E_rec in the paper).
bankRecoveryEdges :: [Edge String Char]
bankRecoveryEdges = edgesFromStrings [("mail", "bank", 'r'), ("passport", "bank", 'p')]

-- | Initial scores: how hard each credential is for an attacker to obtain.
bankStrength :: Num d => Vertex String -> d
bankStrength (V "pwd_mail") = 1
bankStrength (V "pwd_bank") = 1
bankStrength (V "phone") = 2
bankStrength (V "passport") = 10
bankStrength _ = 0

v :: String -> Vertex String
v = V

-- * Single-character graphs for hand-written cases.

vc :: Char -> Vertex Char
vc = V

edge :: Char -> Char -> Char -> Edge Char Char
edge s t c = E (V s) (V t) (C c)

graph :: String -> [(Char, Char, Char)] -> String -> Graph Char Char
graph vs es cs = G (map V vs) [edge s t c | (s, t, c) <- es] (map C cs)

-- * Exhaustive enumerations of all small graphs.

-- | Every graph over vertices a, b, c and colours r, g (no self-loops),
-- including cyclic ones: 4096 graphs.
allGraphs3 :: [Graph Char Char]
allGraphs3 = allGraphsWith (\s t -> s /= t) "abc" "rg"

-- | Every acyclic graph over vertices a..d and colours r, g, where edges only
-- go from a lower to a higher vertex: 4096 graphs.
allAcyclicGraphs4 :: [Graph Char Char]
allAcyclicGraphs4 = allGraphsWith (<) "abcd" "rg"

-- | Every single-colour graph over vertices a..d (no self-loops), including
-- cyclic ones: 4096 graphs.
allMonochromeGraphs4 :: [Graph Char Char]
allMonochromeGraphs4 = allGraphsWith (/=) "abcd" "r"

allGraphsWith :: (Char -> Char -> Bool) -> String -> String -> [Graph Char Char]
allGraphsWith allowed vs cs =
  [ G (map V vs) es (map C cs)
  | es <- subsequences [edge s t c | s <- vs, t <- vs, allowed s t, c <- cs] ]

isAcyclic :: Graph Char Char -> Bool
isAcyclic g = all (\x -> not (reaches x x)) (vertices g)
  where
    reaches from to = go [] (successors from)
      where
        go _ [] = False
        go seen (y:ys)
          | y == to = True
          | y `elem` seen = go seen ys
          | otherwise = go (y : seen) (successors y ++ ys)
    successors x = [edgeTarget e | e <- edges g, edgeSource e == x]

-- | A compact rendering for counterexamples.
newtype Shown = Shown (Graph Char Char)

instance Show Shown where
  show (Shown g) = unwords [[s, '>', t, '/', c] | E (V s) (V t) (C c) <- edges g]
