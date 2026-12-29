-- | Lockout bases that are correct on graphs with cycles.
--
-- 'AccountAccessGraphs.lockoutBase' follows the paper: losing L locks out v
-- when v is in the least fixpoint 'lockoutFrom' of L. On a cycle that
-- fixpoint never forces the accounts of the cycle out, so they keep each other
-- alive, and the algorithm is wrong there as well (see README.md, Known
-- issues).
--
-- This module asks instead whether the account can be rebuilt from what is
-- left (a cold start, without open sessions):
--
-- > losing L (a subset of V_init) locks out v  iff  v is not in accessFrom (V_init \ L)
--
-- v is accessible from a set S of V_init exactly when S contains a set of its
-- access base. So L locks out v exactly when L meets every set of the access
-- base, and the lockout base is the family of minimal such sets: the minimal
-- transversals of the access base. 'accessBase' is correct on cyclic graphs,
-- and so is this.
--
-- On acyclic graphs with V_init = the vertices without incoming edges, the
-- result is the same as 'lockoutBase'. When V_init leaves out a vertex
-- without incoming edges, that vertex counts as not held here, whereas
-- 'lockoutFrom' treats it as held. An account in V_init is only lost if it is
-- in L itself, so 'minLockout' (V_init = all vertices) has no counterpart.
module AccountGraphLockout
  ( locksOut
  , coldLockoutBase
  , coldRedundantRecovery
  , minimalTransversals
  ) where

import AccountAccessGraphs

import Data.List (foldl', nub, sort)

-- | @locksOut g vInit v l@: starting from @vInit@ without the vertices in
-- @l@, @v@ cannot be reached.
locksOut :: (Ord a, Ord b) => Graph a b -> [Vertex a] -> Vertex a -> [Vertex a] -> Bool
locksOut g vInit v l = v `notElem` accessFrom g [x | x <- vInit, x `notElem` l]

-- | The minimal subsets L of V_init with 'locksOut'. If v cannot be reached
-- from V_init at all, the result is @[[]]@: nothing needs to be lost.
coldLockoutBase :: (Ord a, Ord b) => Graph a b -> Vertex a -> [Vertex a] -> [[Vertex a]]
coldLockoutBase g v vInit = minimalTransversals (accessBase g v vInit)

-- | Removing the recovery edges @erec@ leaves the lockout base of @v@
-- unchanged: the recovery protects against no loss and only adds ways in.
-- Like 'redundantRecovery', but with 'coldLockoutBase'.
coldRedundantRecovery :: (Ord a, Ord b) => Graph a b -> [Vertex a] -> [Edge a b] -> Vertex a -> Bool
coldRedundantRecovery g vInit erec v =
  normalise (coldLockoutBase g v vInit) == normalise (coldLockoutBase (removeEdges erec g) v vInit)
  where normalise = nub . sort . map (nub . sort)

-- | The minimal sets that share an element with every given set. No sets
-- give @[[]]@; a family with the empty set gives @[]@.
minimalTransversals :: Ord a => [[a]] -> [[a]]
minimalTransversals = foldl' step [[]] . map (nub . sort)
  where
    step ts a = minimal (concat [if any (`elem` a) t then [t] else [sort (x : t) | x <- a] | t <- ts])
    minimal xss = let ys = nub xss in [x | x <- ys, not (any (`isProperSubsetOf` x) ys)]
    isProperSubsetOf a b = length a < length b && all (`elem` b) a
