-- | Tests for the cold-start lockout base (AccountGraphLockout), which is
-- correct on cyclic graphs.
module LockoutTests (coldLockoutTests) where

import AccountAccessGraphs
import AccountGraphAnalysis
import AccountGraphFile
import AccountGraphLockout
import Build
import Fixtures
import Harness

import Data.List (subsequences)

coldLockoutTests :: Test
coldLockoutTests = group "cold-start lockout base (AccountGraphLockout)"
  [ test "minimalTransversals"
      [ assertSetOfSets "no sets: the empty set hits them all" [[]] (minimalTransversals ([] :: [[Char]]))
      , assertSetOfSets "the empty set cannot be hit" [] (minimalTransversals ["ab", ""])
      , assertSetOfSets "one set" ["a", "b"] (minimalTransversals ["ab"])
      , assertSetOfSets "two sets" ["ac", "ad", "bc", "bd"] (minimalTransversals ["ab", "cd"])
      , assertSetOfSets "shared element" ["b", "ac"] (minimalTransversals ["ab", "bc"])
      , forAll (subsequences (powerset "abc")) $ \xss ->
          assertSetOfSets "minimal sets hitting every set"
            (minimalSets [t | t <- powerset "abc", all (any (`elem` t)) xss])
            (minimalTransversals xss)
      ]
  , test "coldLockoutBase = minimal subsets of V_init that lock out (cycles allowed)"
      [ matchesDefinition allGraphs3
      , matchesDefinition allMonochromeGraphs4
      ]
  , test "coldLockoutBase = minimal subsets of V_init that lock out (4 vertices, 2 colours, acyclic)"
      [ matchesDefinition allAcyclicGraphs4 ]
  , test "coldLockoutBase = lockoutBase on acyclic graphs, V_init = vertices without incoming edges"
      [ forAll [ (Shown g, x)
               | g <- filter isAcyclic allGraphs3 ++ allAcyclicGraphs4
               , x <- vertices g, hasIncomingEdge g x ] $ \(Shown g, x) ->
          let s = roots g
          in assertSetOfSets "lockout" (lockoutBase g x s) (coldLockoutBase g x s)
      ]
  , test "cycles"
      -- b needs a; a can be regained through b (colour g) or through c (colour r).
      -- From c alone, losing c leaves no way into b.
      [ let g = graph "abc" [('a', 'b', 'r'), ('b', 'a', 'g'), ('c', 'a', 'r')] "rg"
        in assertSetOfSets "{c} locks out b" [[vc 'c']] (coldLockoutBase g (vc 'b') [vc 'c'])
      -- a and b only open each other: no access, so nothing needs to be lost.
      , let g = graph "abc" [('a', 'b', 'r'), ('b', 'a', 'r'), ('c', 'a', 'r')] "r"
        in assertSetOfSets "no access" [[]] (coldLockoutBase g (vc 'b') [vc 'c'])
      ]
  , test "a cycle broken by recovery codes"
      [ withGraph cycleSrc $ \ag ->
          let reports = analyseAccounts ag
              of_ x = [r | r <- reports, arAccount r == V x]
          in assertEqual "vault access" [[[V "codes", V "master"]]] (map arAccess (of_ "vault"))
             ++ assertEqual "losing the codes locks out vault"
                  [[[V "codes"], [V "master"]]] (map arLockout (of_ "vault"))
             ++ assertEqual "and authenticator" [[[V "codes"], [V "master"]]] (map arLockout (of_ "authenticator"))
             ++ assertEqual "the recovery is not redundant" [Just False] (map arRecoveryRedundant (of_ "vault"))
             ++ assertSetOfSets "lockoutBase (paper) misses {codes}"
                  [[V "master"]] (lockoutBase (agGraph ag) (V "vault") (initOrRoots ag))
      , withGraph (cycleSrc ++ ["other" :<- ["codes"]]) $ \ag ->
          assertEqual "credential report: codes locks out vault and authenticator"
            [[V "vault", V "totp_vault", V "authenticator", V "other"]]
            [crLocksOut c | c <- analyseCredentials ag (analyseAccounts ag), crCredential c == V "codes"]
      , withGraph [Init ["master"], "vault" :<- ["master", "totp_vault"], "vault" :<~ ["master", "codes"], "totp_vault" :<- ["authenticator"], "authenticator" :<- ["vault"]] $ \ag ->
          assertEqual "codes not in V_init: no access, lockout [[]]"
            [([], [[]])] [(arAccess r, arLockout r) | r <- analyseAccounts ag, arAccount r == V "vault"]
      ]
  , test "isBackdoorFor = hasBackdoor with a 0/1 attacker model (all 3-vertex graphs, recovery = colour g)"
      [ forAll [ (Shown g, x, s) | g <- allGraphs3, x <- vertices g, hasIncomingEdge g x
               , s <- subsequences (vertices g) ] $ \(Shown g, x, s) ->
          let erec = [e | e <- edges g, edgeColor e == C 'g']
              withRec = accessBase g x s
              withoutRec = accessBase (removeEdges erec g) x s
          in concat
               [ assertEqual ("attacker holds " ++ held) paper (isBackdoorFor g erec (map V held) x)
               | held <- subsequences [h | V h <- s]
               , let scheme = maxThenMin s (\(V y) -> if y `elem` held then 0 else 1 :: Int)
                     score base = if null base then 1 else scoreFromBase scheme base
                     paper = hasBackdoorFromScores (score withRec) (score withoutRec) (<=) ]
      , let g = graph "abc" [('a', 'b', 'r'), ('b', 'c', 'g')] "rg"
        in assertBool "the attacker may hold vertices outside V_init"
             (isBackdoorFor g [edge 'b' 'c' 'g'] [vc 'b'] (vc 'c'))
      ]
  , test "coldRedundantRecovery"
      [ let g = graph "abx" [('a', 'x', 'l'), ('b', 'x', 'r')] "lr"
        in assertBool "independent recovery is not redundant"
             (not (coldRedundantRecovery g [vc 'a', vc 'b'] [edge 'b' 'x' 'r'] (vc 'x')))
      , let g = graph "abx" [('a', 'b', 'l'), ('a', 'x', 'l'), ('b', 'x', 'r')] "lr"
        in assertBool "recovery depending on the same credential is redundant"
             (coldRedundantRecovery g [vc 'a'] [edge 'b' 'x' 'r'] (vc 'x'))
      ]
  ]
  where
    cycleSrc =
      [ Init ["master", "codes"]
      , "vault" :<- ["master", "totp_vault"]
      , "vault" :<~ ["master", "codes"]
      , "totp_vault" :<- ["authenticator"]
      , "authenticator" :<- ["vault"]
      ]
    roots g = [x | x <- vertices g, not (hasIncomingEdge g x)]

matchesDefinition :: [Graph Char Char] -> Check
matchesDefinition gs =
  forAll [(Shown g, x, s) | g <- gs, x <- vertices g, s <- subsequences (vertices g)] $ \(Shown g, x, s) ->
    assertSetOfSets "coldLockoutBase"
      (minimalSets [l | l <- subsequences s, locksOut g s x l]) (coldLockoutBase g x s)
