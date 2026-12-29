-- | Graphs for tests, written in Haskell: what a graph file says, line by
-- line, without the file.
module Build
  ( Line (..)
  , graphOf
  , withGraph
  ) where

import AccountGraphFile
import Harness

import Data.List (nub)

-- | @"bank" :<- ["pwd", "phone"]@: a way into bank; @:<~@: a recovery way.
-- Things come in order of first appearance, the target before its sources.
-- Without 'Init', the things without ways in are held ('agInit' is
-- 'Nothing').
data Line
  = String :<- [String]
  | String :<~ [String]
  | Init [String]
  | Kinds Kind [String]
  | Attacker String [String]
  | Vertices [String]

infix 1 :<-, :<~

graphOf :: [Line] -> Either String AccountGraph
graphOf ls = case unknown ++ either id (const []) built of
  [] -> fmap withInit (either (Left . unlines) Right built)
  errs -> Left (unlines errs)
  where
    names = nub (concatMap appear ls)
    appear l = case l of
      t :<- ss -> t : ss
      t :<~ ss -> t : ss
      Vertices ns -> ns
      _ -> []
    held = concat [ns | Init ns <- ls]
    kinds = [(n, k) | Kinds k ns <- ls, n <- ns]
    attackers = [ (a, nub (concat [hs | Attacker a' hs <- ls, a' == a]))
                | a <- nub [a | Attacker a _ <- ls] ]
    ways n = [Way ss r False | (t, ss, r) <- definitions, t == n]
    definitions = concat [ [(t, ss, False) | (t :<- ss) <- [l]] ++ [(t, ss, True) | (t :<~ ss) <- [l]] | l <- ls ]
    unknown = [ "unknown vertex " ++ show n | n <- nub (held ++ map fst kinds), n `notElem` names ]
    built = buildAccountGraph [Thing n (lookup n kinds) (n `elem` held) (ways n) | n <- names] attackers
    withInit ag = if null [() | Init _ <- ls] then ag { agInit = Nothing } else ag

-- | Run checks on a graph; a graph with errors fails the test.
withGraph :: [Line] -> (AccountGraph -> Check) -> Check
withGraph ls k = either (\e -> ["bad graph: " ++ e]) k (graphOf ls)
