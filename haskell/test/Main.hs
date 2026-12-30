module Main (main) where

import AccountAccessGraphs
import Fixtures
import GraphDotTests (graphDotTests)
import GraphFileTests (graphFileTests)
import Harness
import LockoutTests (coldLockoutTests)

import Data.List (nub, sort, subsequences)
import qualified Data.Map as Map

main :: IO ()
main = do
  -- relative to the package directory, where cabal test and run-tests.sh run
  bankFile <- readFile "examples/bank.json"
  runTests (allTests bankFile)

allTests :: String -> Test
allTests bankFile = group "account-access-graphs"
  [ graphTests
  , setHelperTests
  , accessTests
  , lockoutTests
  , idGraphTests
  , scoringTests
  , predicateTests
  , exhaustiveTests
  , knownIssues
  , coldLockoutTests
  , graphFileTests bankFile
  , graphDotTests
  ]

-- | Sets of sets, ignoring order and duplicates.
norm :: Ord a => [[a]] -> [[a]]
norm = nub . sort . map (nub . sort)

------------------------------------------------------------------------------
-- Graph construction and accessors

graphTests :: Test
graphTests = group "graph construction and accessors"
  [ test "verticesFromStrings / edgesFromStrings"
      [ assertEqual "vertices" [V "x", V "y"] (verticesFromStrings ["x", "y"])
      , assertEqual "edges" [E (V "x") (V "y") (C 'r')] (edgesFromStrings [("x", "y", 'r')])
      ]
  , test "graph and edge accessors"
      [ assertEqual "vertices" (verticesFromStrings bankVertexNames) (vertices bankGraph)
      , assertEqual "edges" bankEdges (edges bankGraph)
      , assertEqual "colors" bankColors (colors bankGraph)
      , assertEqual "edgeSource" (V 'a') (edgeSource (edge 'a' 'b' 'r'))
      , assertEqual "edgeTarget" (V 'b') (edgeTarget (edge 'a' 'b' 'r'))
      , assertEqual "edgeColor" (C 'r') (edgeColor (edge 'a' 'b' 'r'))
      ]
  , test "areColorsConsistent"
      [ assertBool "bank graph only uses declared colours" (areColorsConsistent bankGraph)
      , assertBool "undeclared colour is detected"
          (not (areColorsConsistent (graph "ab" [('a', 'b', 'x')] "r")))
      , assertBool "graph without edges is consistent" (areColorsConsistent (graph "ab" [] ""))
      ]
  , test "incoming / hasIncomingEdge / colorsWithIncomingEdges"
      [ assertEqual "incoming bank, colour a" [v "pwd_bank", v "phone"] (incoming bankGraph (v "bank") (C 'a'))
      , assertEqual "incoming bank, colour r" [v "mail"] (incoming bankGraph (v "bank") (C 'r'))
      , assertEqual "no incoming of unused colour" [] (incoming bankGraph (v "mail") (C 'p'))
      , assertBool "bank has incoming edges" (hasIncomingEdge bankGraph (v "bank"))
      , assertBool "credentials have none" (not (hasIncomingEdge bankGraph (v "phone")))
      , assertEqual "colours into bank" [C 'a', C 'r', C 'p'] (colorsWithIncomingEdges bankGraph (v "bank"))
      , assertEqual "colours into mail" [C 'a'] (colorsWithIncomingEdges bankGraph (v "mail"))
      , assertBool "hasIncomingEdgeOfColor" (hasIncomingEdgeOfColor bankGraph (v "bank") (C 'p'))
      , assertBool "not hasIncomingEdgeOfColor" (not (hasIncomingEdgeOfColor bankGraph (v "mail") (C 'p')))
      ]
  , test "verticesWithEdgesTo / reachableVertices"
      [ assertEqual "predecessors of bank" [v "pwd_bank", v "phone", v "passport", v "mail"]
          (verticesWithEdgesTo bankGraph (v "bank"))
      , assertEqual "everything leads to bank" (vertices bankGraph) (reachableVertices bankGraph [v "bank"])
      , assertEqual "mail is reached only from its password" [v "pwd_mail", v "mail"]
          (reachableVertices bankGraph [v "mail"])
      ]
  , test "removeEdges"
      [ assertEqual "recovery edges removed"
          (edgesFromStrings [("pwd_mail", "mail", 'a'), ("pwd_bank", "bank", 'a'), ("phone", "bank", 'a')])
          (edges (removeEdges bankRecoveryEdges bankGraph))
      , assertEqual "vertices kept" (vertices bankGraph) (vertices (removeEdges bankRecoveryEdges bankGraph))
      , assertEqual "colours kept" (colors bankGraph) (colors (removeEdges bankRecoveryEdges bankGraph))
      , assertEqual "removing absent edges is a no-op" (edges bankGraph)
          (edges (removeEdges (edgesFromStrings [("bank", "mail", 'r')]) bankGraph))
      ]
  ]

------------------------------------------------------------------------------
-- Set helper functions

setHelperTests :: Test
setHelperTests = group "set helpers"
  [ test "isSubsetOrEqual"
      [ assertBool "[] <= []" (isSubsetOrEqual ([] :: [Int]) [])
      , assertBool "[] <= [1]" (isSubsetOrEqual [] [1 :: Int])
      , assertBool "order is ignored" (isSubsetOrEqual [2, 1] [1, 2, 3 :: Int])
      , assertBool "[1] not <= []" (not (isSubsetOrEqual [1 :: Int] []))
      , assertBool "[4] not <= [1,2]" (not (isSubsetOrEqual [4] [1, 2 :: Int]))
      ]
  , test "isProperSubset / containsProperSubset"
      [ assertBool "[1] < [1,2]" (isProperSubset [1] [1, 2 :: Int])
      , assertBool "[1,2] not < [2,1]" (not (isProperSubset [1, 2] [2, 1 :: Int]))
      , assertBool "[3] not < [1,2]" (not (isProperSubset [3] [1, 2 :: Int]))
      , assertBool "[1,2] contains [2] as proper subset" (containsProperSubset [1, 2] [[3], [2 :: Int]])
      , assertBool "no proper subset" (not (containsProperSubset [1, 2] [[1, 2], [3 :: Int]]))
      ]
  , test "intersectionNonempty"
      [ assertBool "overlap" (intersectionNonempty [1, 2] [2, 3 :: Int])
      , assertBool "disjoint" (not (intersectionNonempty [1, 2] [3 :: Int]))
      , assertBool "empty" (not (intersectionNonempty [] [1 :: Int]))
      ]
  , test "powerset / properSubsets / nElementSets"
      [ assertEqual "powerset" [[1, 2], [1], [2], []] (powerset [1, 2 :: Int])
      , assertEqual "powerset []" [[]] (powerset ([] :: [Int]))
      , assertEqual "powerset size" (2 ^ (5 :: Int)) (length (powerset [1 .. 5 :: Int]))
      , assertEqual "properSubsets" [[1], [2], []] (properSubsets [1, 2 :: Int])
      , assertEqual "nElementSets" [[1, 2], [1, 3], [2, 3]] (nElementSets (powerset [1, 2, 3 :: Int]) 2)
      ]
  , test "appendAll / unionListOfLists / removeDuplicates"
      [ assertEqual "appendAll" [1, 2, 2, 3] (appendAll [[1, 2], [2, 3 :: Int]])
      , assertEqual "unionListOfLists" [1, 2, 3] (unionListOfLists [[3, 2], [2, 1 :: Int]])
      , assertEqual "removeDuplicates sorts" [1, 2, 3] (removeDuplicates [3, 1, 3, 2, 1 :: Int])
      ]
  , test "pairsFromTwoLists"
      [ assertEqual "zips to the shorter" [(1, 4), (2, 5)] (pairsFromTwoLists [1, 2, 3] [4, 5 :: Int])
      , assertEqual "empty" [] (pairsFromTwoLists [] [1 :: Int])
      ]
  , test "minimalSets"
      [ assertEqual "drops supersets" [[1], [3]] (minimalSets [[1, 2], [1], [3], [1, 3 :: Int]])
      , assertEqual "keeps incomparable sets" [[1, 2], [2, 3]] (minimalSets [[1, 2], [2, 3 :: Int]])
      , assertEqual "empty set is minimal" [[]] (minimalSets [[1], [], [2 :: Int]])
      ]
  , test "unionOfCombinations"
      [ assertEqual "pairwise unions" [[1, 2, 3], [2, 3]] (unionOfCombinations [[[1], [2]], [[2, 3 :: Int]]])
      , assertEqual "no lists" [[]] (unionOfCombinations ([] :: [[[Int]]]))
      , assertEqual "a list without options kills all combinations" []
          (unionOfCombinations [[[1]], [] :: [[Int]]])
      ]
  , test "takeOneOfEach"
      [ assertEqual "cartesian product" [[1, 3, 4], [1, 3, 5], [2, 3, 4], [2, 3, 5]]
          (takeOneOfEach [[1, 2], [3], [4, 5 :: Int]])
      , assertEqual "single list" [[1], [2]] (takeOneOfEach [[1, 2 :: Int]])
      , assertEqual "no lists" [] (takeOneOfEach ([] :: [[Int]]))
      , assertEqual "an empty list" [] (takeOneOfEach [[1], [] :: [Int]])
      , assertBool "size is the product of the lengths"
          (length (takeOneOfEach [[1, 2, 3], [4, 5], [6, 7 :: Int]]) == 12)
      ]
  , test "haveSameElements"
      [ assertBool "order is ignored" (haveSameElements [1, 2, 3] [3, 1, 2 :: Int])
      , assertBool "different elements" (not (haveSameElements [1, 2] [1, 3 :: Int]))
      , assertBool "extra element" (not (haveSameElements [1, 2] [1, 2, 3 :: Int]))
      ]
  ]

------------------------------------------------------------------------------
-- Access sets (Section 3)

accessTests :: Test
accessTests = group "access"
  [ test "accessFrom"
      [ assertEqual "mail password gives mail and, via recovery, bank"
          [v "pwd_mail", v "mail", v "bank"] (accessFrom bankGraph [v "pwd_mail"])
      , assertEqual "bank password alone is not enough" [v "pwd_bank"] (accessFrom bankGraph [v "pwd_bank"])
      , assertEqual "bank password and phone open bank"
          [v "pwd_bank", v "phone", v "bank"] (accessFrom bankGraph [v "pwd_bank", v "phone"])
      , assertEqual "nothing from nothing" [] (accessFrom bankGraph [])
      ]
  , test "isAccessibleFrom"
      [ assertBool "bank from passport" (isAccessibleFrom bankGraph (v "bank") [v "passport"])
      , assertBool "bank not from phone" (not (isAccessibleFrom bankGraph (v "bank") [v "phone"]))
      , assertBool "a vertex is accessible from itself" (isAccessibleFrom bankGraph (v "bank") [v "bank"])
      ]
  , test "accessBase with credentials as V_init"
      [ assertSetOfSets "bank"
          [[v "pwd_bank", v "phone"], [v "pwd_mail"], [v "passport"]]
          (accessBase bankGraph (v "bank") bankCredentials)
      , assertSetOfSets "mail" [[v "pwd_mail"]] (accessBase bankGraph (v "mail") bankCredentials)
      , assertSetOfSets "credential in V_init" [[v "phone"]] (accessBase bankGraph (v "phone") bankCredentials)
      , assertSetOfSets "root not in V_init" [] (accessBase bankGraph (v "phone") [])
      ]
  , test "minAccessTo uses all vertices as V_init"
      [ assertSetOfSets "bank"
          [[v "pwd_bank", v "phone"], [v "pwd_mail"], [v "mail"], [v "passport"], [v "bank"]]
          (minAccessTo bankGraph (v "bank"))
      ]
  , test "accessTo enumerates every access set"
      [ assertBool "every access set contains a minimal one"
          (all (\s -> any (`isSubsetOrEqual` s) (minAccessTo bankGraph (v "mail"))) (accessTo bankGraph (v "mail")))
      , assertEqual "access sets of mail" 48 (length (accessTo bankGraph (v "mail")))
      ]
  , test "cyclic graph: mutual recovery"
      -- a and b can recover each other; each also has its own credential.
      [ let g = graph "abxy" [('x', 'a', 'l'), ('y', 'b', 'l'), ('b', 'a', 'r'), ('a', 'b', 'r')] "lr"
        in assertSetOfSets "a" [[vc 'x'], [vc 'y']] (accessBase g (vc 'a') [vc 'x', vc 'y'])
      ]
  ]

------------------------------------------------------------------------------
-- Lockout sets (Section 5)

lockoutTests :: Test
lockoutTests = group "lockout"
  [ test "lockoutFrom"
      [ assertEqual "losing mail password and phone loses mail only"
          [v "pwd_mail", v "phone", v "mail"] (lockoutFrom bankGraph [v "pwd_mail", v "phone"])
      , assertEqual "also losing the passport loses bank"
          [v "pwd_mail", v "phone", v "passport", v "mail", v "bank"]
          (lockoutFrom bankGraph [v "pwd_mail", v "phone", v "passport"])
      ]
  , test "isInLockoutFrom"
      [ assertBool "bank locked" (isInLockoutFrom bankGraph (v "bank") [v "pwd_bank", v "mail", v "passport"])
      , assertBool "bank not locked" (not (isInLockoutFrom bankGraph (v "bank") [v "pwd_bank", v "mail"]))
      ]
  , test "lockoutBase with credentials as V_init"
      [ assertSetOfSets "bank"
          [[v "phone", v "pwd_mail", v "passport"], [v "pwd_bank", v "pwd_mail", v "passport"]]
          (lockoutBase bankGraph (v "bank") bankCredentials)
      , assertSetOfSets "mail" [[v "pwd_mail"]] (lockoutBase bankGraph (v "mail") bankCredentials)
      ]
  , test "minLockout uses all vertices as V_init"
      [ assertSetOfSets "bank"
          [ [v "phone", v "mail", v "passport"], [v "phone", v "pwd_mail", v "passport"]
          , [v "pwd_bank", v "mail", v "passport"], [v "pwd_bank", v "pwd_mail", v "passport"]
          , [v "bank"] ]
          (minLockout bankGraph (v "bank"))
      ]
  , test "same colour: one lost credential suffices; different colours: all needed"
      [ assertSetOfSets "same colour" [[vc 'a'], [vc 'b'], [vc 'c']]
          (minLockout (graph "abc" [('a', 'c', 'r'), ('b', 'c', 'r')] "r") (vc 'c'))
      , assertSetOfSets "different colours" [[vc 'a', vc 'b'], [vc 'c']]
          (minLockout (graph "abc" [('a', 'c', 'r'), ('b', 'c', 'g')] "rg") (vc 'c'))
      ]
  ]

------------------------------------------------------------------------------
-- Id graphs (what the programs generated by the Java front end used)

idGraphTests :: Test
idGraphTests = group "id graphs"
  [ test "vertex <-> id maps"
      [ assertEqual "ids start at 1" (Map.fromList [(V 'a', 1), (V 'b', 2)]) (vertexToIdMap [vc 'a', vc 'b'])
      , assertEqual "inverse" (Map.fromList [(1, V 'a'), (2, V 'b')]) (idToVertexMap [vc 'a', vc 'b'])
      , assertEqual "getVertexId" 6 (getVertexId bankIds (v "bank"))
      , assertEqual "getVertexFromId" (v "phone") (getVertexFromId bankBack 3)
      , assertEqual "getBaseFromIdBase" [[v "pwd_mail", v "bank"]] (getBaseFromIdBase bankBack [[1, 6]])
      ]
  , test "toIdGraph"
      [ assertEqual "vertices" [1 .. 6] (verticesId bankIdGraph)
      , assertEqual "edges" [(1, 5, C 'a'), (2, 6, C 'a'), (3, 6, C 'a'), (5, 6, C 'r'), (4, 6, C 'p')]
          (edgesId bankIdGraph)
      , assertEqual "colours" bankColors (colorsId bankIdGraph)
      , assertEqual "edge accessors" (5, 6, C 'r')
          (let e = edgesId bankIdGraph !! 3 in (edgeSourceId e, edgeTargetId e, edgeColorId e))
      , assertEqual "incomingId" [2, 3] (incomingId bankIdGraph 6 (C 'a'))
      , assertBool "hasIncomingEdgeId" (hasIncomingEdgeId bankIdGraph 6 && not (hasIncomingEdgeId bankIdGraph 1))
      , assertEqual "removeEdgesId" [(1, 5, C 'a')] (edgesId (removeEdgesId [(2, 6, C 'a'), (3, 6, C 'a'), (5, 6, C 'r'), (4, 6, C 'p')] bankIdGraph))
      ]
  , test "accessBaseId / lockoutBaseId match the vertex versions"
      [ assertSetOfSets "access"
          (accessBase bankGraph (v "bank") bankCredentials)
          (getBaseFromIdBase bankBack (accessBaseId bankIds bankIdGraph (v "bank") bankCredentials))
      , assertSetOfSets "lockout"
          (lockoutBase bankGraph (v "bank") bankCredentials)
          (getBaseFromIdBase bankBack (lockoutBaseId bankIds bankIdGraph (v "bank") bankCredentials))
      ]
  ]
  where
    bankIds = vertexToIdMap (vertices bankGraph)
    bankBack = idToVertexMap (vertices bankGraph)
    bankIdGraph = toIdGraph bankIds bankGraph

------------------------------------------------------------------------------
-- Scoring schemes (Sections 4 and 5)

scoringTests :: Test
scoringTests = group "scoring schemes"
  [ test "scheme accessors and evalSet"
      [ assertEqual "vsInit" bankCredentials (vsInit sumScheme)
      , assertEqual "initialScore" 2 (initialScore sumScheme (v "phone"))
      , assertEqual "eval" 6 (eval sumScheme [1, 2, 3])
      , assertEqual "combine" 1 (combine sumScheme [4, 1, 3])
      , assertEqual "evalSet" 3 (evalSet sumScheme [v "pwd_bank", v "phone"])
      , assertEqual "scoreFromBase" 3 (scoreFromBase sumScheme [[v "pwd_bank", v "phone"], [v "passport"]])
      ]
  , test "sumThenMin"
      [ assertEqual "security of bank: weakest access set is the mail password" 1
          (securityScore sumScheme bankGraph (v "bank"))
      , assertEqual "security of bank without recovery: password + phone" 3
          (securityScore sumScheme (removeEdges bankRecoveryEdges bankGraph) (v "bank"))
      , assertEqual "recoverability of bank" 12 (recoverabilityScore sumScheme bankGraph (v "bank"))
      , assertEqual "recoverability of bank without recovery" 1
          (recoverabilityScore sumScheme (removeEdges bankRecoveryEdges bankGraph) (v "bank"))
      ]
  , test "maxThenMin and the simple attacker models"
      [ assertEqual "maxThenMin" 1 (securityScore (maxThenMin bankCredentials bankStrength) bankGraph (v "bank") :: Int)
      , assertEqual "pwdAttacker" 0 (securityScore (pwdAttacker bankCredentials pwdVuln) bankGraph (v "bank") :: Int)
      , assertEqual "deviceStealAttacker" 1
          (securityScore (deviceStealAttacker bankCredentials phoneVuln) bankGraph (v "bank") :: Int)
      , assertEqual "simPortAttacker" 1
          (securityScore (simPortAttacker bankCredentials phoneVuln) bankGraph (v "bank") :: Int)
      , assertEqual "weakSecretsAttacker" 0
          (securityScore (weakSecretsAttacker bankCredentials pwdVuln) bankGraph (v "mail") :: Int)
      , assertEqual "attackerHierarchy" 1
          (securityScore (attackerHierarchy bankCredentials hierarchy) bankGraph (v "bank") :: Int)
      ]
  , test "multiset orders"
      [ assertBool "[1,5] <= [5,2]" (multisetLess [1, 5] [5, 2 :: Int])
      , assertBool "[1,5] not <= [2,3]" (not (multisetLess [1, 5] [2, 3 :: Int]))
      , assertBool "shorter can be smaller" (multisetLess [3] [1, 5 :: Int])
      , assertBool "longer is never smaller" (not (multisetLess [1, 1] [5 :: Int]))
      , assertBool "reflexive" (multisetLess [2, 1] [1, 2 :: Int])
      , assertBool "strict is irreflexive" (not (multisetStrictlyLess [2, 1] [1, 2 :: Int]))
      , assertBool "strict" (multisetStrictlyLess [1] [1, 2 :: Int])
      , assertEqual "minimal" [[3], [2, 2]] (minimal [[1, 5], [5, 2], [3], [2, 2 :: Int]])
      , assertBool "setOfMultisetsLess" (setOfMultisetsLess [[1], [9]] [[2, 2], [3 :: Int]])
      , assertBool "not setOfMultisetsLess" (not (setOfMultisetsLess [[5]] [[2, 2], [3 :: Int]]))
      ]
  , test "setsOfMultisets"
      [ assertEqual "distributedProductOfTwo" [[1, 3], [2, 3]] (distributedProductOfTwo [[1], [2]] [[3 :: Int]])
      , assertEqual "distributedProduct" [[1, 3], [2, 3]] (distributedProduct [[[1], [2]], [[3 :: Int]]])
      , assertEqual "distributedProduct []" [[]] (distributedProduct ([] :: [[[Int]]]))
      , assertEqual "minimalOfUnion" [[1]] (minimalOfUnion [[[1], [2]], [[1, 1 :: Int]]])
      , assertEqual "security of bank" [[1]]
          (securityScore (setsOfMultisets bankCredentials (\x -> [[bankStrength x]])) bankGraph (v "bank") :: [[Int]])
      ]
  , test "attribute tuples"
      [ assertBool "tupleLess" (tupleLess (Rem, NoSkill) (Loc, SomeSkill))
      , assertBool "tupleLess is a product order" (not (tupleLess (Loc, NoSkill) (Rem, ExpSkill)))
      , assertBool "tupleStrictlyLess irreflexive" (not (tupleStrictlyLess (Loc, NoSkill) (Loc, NoSkill)))
      , assertBool "setOfTuplesLess" (setOfTuplesLess [(Rem, NoSkill)] [(Loc, SomeSkill), (Rem, ExpSkill)])
      , assertEqual "compMaxTwoTuples" (Loc, ExpSkill) (compMaxTwoTuples (Rem, ExpSkill) (Loc, NoSkill))
      , assertEqual "compMaxTuples" [(Loc, ExpSkill)] (compMaxTuples [[(Rem, ExpSkill)], [(Loc, NoSkill)]])
      , assertEqual "compMaxTuples of nothing" [(Rem, NoSkill)] (compMaxTuples [])
      , assertEqual "minimalTuples" [(Rem, ExpSkill), (Loc, NoSkill)]
          (minimalTuples [(Rem, ExpSkill), (Loc, SomeSkill), (Loc, NoSkill)])
      , assertEqual "security of bank: remote expert or local with some skill"
          [(Rem, ExpSkill), (Loc, SomeSkill)]
          (securityScore (attributeTuples bankCredentials attacker) bankGraph (v "bank"))
      ]
  , test "secrecy and location schemes"
      [ assertEqual "secrecy" NoSecret
          (securityScore (secrecyScoringScheme bankCredentials secrecy) bankGraph (v "bank"))
      , assertEqual "secrecy without recovery" Secret
          (securityScore (secrecyScoringScheme bankCredentials secrecy) (removeEdges bankRecoveryEdges bankGraph) (v "bank"))
      , assertEqual "location" Rem
          (securityScore (locationScoringScheme bankCredentials location) bankGraph (v "bank"))
      , assertEqual "location without recovery" Loc
          (securityScore (locationScoringScheme bankCredentials location) (removeEdges bankRecoveryEdges bankGraph) (v "bank"))
      ]
  ]
  where
    sumScheme :: ScoringScheme String Int
    sumScheme = sumThenMin bankCredentials bankStrength
    -- 0 = vulnerable, 1 = not vulnerable
    pwdVuln x = if x `elem` [v "pwd_mail", v "pwd_bank"] then 0 else 1
    phoneVuln x = if x == v "phone" then 0 else 1
    hierarchy x = case x of
      V "phone" -> 2
      V "passport" -> 3
      _ -> 1
    attacker x = case x of
      V "pwd_mail" -> [(Rem, ExpSkill)]
      V "pwd_bank" -> [(Rem, SomeSkill)]
      V "phone" -> [(Loc, NoSkill)]
      _ -> [(Loc, ExpSkill)]
    secrecy x = if x == v "pwd_mail" then NoSecret else Secret
    location x = if x `elem` [v "phone", v "passport"] then Loc else Rem

------------------------------------------------------------------------------
-- Predicates (Section 6)

predicateTests :: Test
predicateTests = group "predicates"
  [ test "hasBackdoor"
      [ assertBool "e-mail recovery lowers the bank's security"
          (hasBackdoor bankGraph sumScheme bankRecoveryEdges (<=) (v "bank"))
      , assertBool "passport recovery alone is no backdoor"
          (not (hasBackdoor bankGraph sumScheme (edgesFromStrings [("passport", "bank", 'p')]) (<=) (v "bank")))
      , assertBool "mail has no recovery edges" (not (hasBackdoor bankGraph sumScheme bankRecoveryEdges (<=) (v "mail")))
      , assertBool "hasBackdoorFromScores" (hasBackdoorFromScores 1 3 ((<=) :: Int -> Int -> Bool))
      , assertBool "equal scores are no backdoor" (not (hasBackdoorFromScores 3 3 ((<=) :: Int -> Int -> Bool)))
      ]
  , test "ineffectiveRec"
      [ assertBool "recovery makes the bank harder to lose"
          (not (ineffectiveRec bankGraph sumScheme bankRecoveryEdges (<=) (v "bank")))
      , assertBool "no recovery edges: trivially ineffective"
          (ineffectiveRec bankGraph sumScheme bankRecoveryEdges (<=) (v "mail"))
      , assertBool "ineffectiveRecFromScores" (ineffectiveRecFromScores 1 1 ((<=) :: Int -> Int -> Bool))
      ]
  , test "inconsistent"
      [ assertBool "important bank is no more secure than mail"
          (inconsistent bankGraph sumScheme importance (v "bank") (v "mail") (<=) True)
      , assertBool "less important mail is fine"
          (not (inconsistent bankGraph sumScheme importance (v "mail") (v "bank") (<=) True))
      , assertBool "recoverability: bank is harder to lose than mail"
          (not (inconsistent bankGraph sumScheme importance (v "bank") (v "mail") (<=) False))
      , assertBool "inconsistentFromScores"
          (inconsistentFromScores importance (v "bank") (v "mail") 1 2 ((<=) :: Int -> Int -> Bool))
      ]
  , test "accessBasesEqual"
      -- y is x plus a credential (like an *_full node); x is opened by a alone
      [ let g = graph "abxy" [('a', 'x', 'r'), ('a', 'y', 'r'), ('b', 'y', 'g')] "rg"
        in assertBool "alternative credential changes the base"
             (not (accessBasesEqual g [vc 'a', vc 'b'] (vc 'x') (vc 'y')))
      , let g = graph "abxy" [('a', 'x', 'r'), ('a', 'y', 'r')] "r"
        in assertBool "same credentials" (accessBasesEqual g [vc 'a', vc 'b'] (vc 'x') (vc 'y'))
      ]
  , test "redundantRecovery"
      [ let g = graph "abx" [('a', 'x', 'l'), ('b', 'x', 'r')] "lr"
        in assertBool "independent recovery is not redundant"
             (not (redundantRecovery g [vc 'a', vc 'b'] [edge 'b' 'x' 'r'] (vc 'x')))
      , let g = graph "abx" [('a', 'b', 'l'), ('a', 'x', 'l'), ('b', 'x', 'r')] "lr"
        in assertBool "recovery depending on the same credential is redundant"
             (redundantRecovery g [vc 'a'] [edge 'b' 'x' 'r'] (vc 'x'))
      ]
  ]
  where
    sumScheme :: ScoringScheme String Int
    sumScheme = sumThenMin bankCredentials bankStrength
    importance x = case x of
      V "bank" -> HighImp
      V "mail" -> MedImp
      _ -> LowImp

------------------------------------------------------------------------------
-- Exhaustive checks of the algorithms against the definitions they implement

exhaustiveTests :: Test
exhaustiveTests = group "exhaustive checks on all small graphs"
  [ test "accessFrom is extensive, idempotent and agrees with isAccessibleFrom"
      [ forAll [(Shown g, s) | g <- allGraphs3, s <- subsequences (vertices g)] $ \(Shown g, s) ->
          let a = accessFrom g s
          in assertBool "extensive" (isSubsetOrEqual s a)
             ++ assertEqual "idempotent" a (accessFrom g a)
             ++ assertEqual "isAccessibleFrom" [x `elem` a | x <- vertices g]
                  [isAccessibleFrom g x s | x <- vertices g]
      ]
  , test "accessFrom is monotone"
      [ forAll [(Shown g, s, t) | g <- allGraphs3, t <- subsequences (vertices g), s <- subsequences t] $
          \(Shown g, s, t) -> assertBool "monotone" (isSubsetOrEqual (accessFrom g s) (accessFrom g t))
      ]
  , test "lockoutFrom is extensive, idempotent and agrees with isInLockoutFrom"
      [ forAll [(Shown g, s) | g <- allGraphs3, s <- subsequences (vertices g)] $ \(Shown g, s) ->
          let l = lockoutFrom g s
          in assertBool "extensive" (isSubsetOrEqual s l)
             ++ assertEqual "idempotent" l (lockoutFrom g l)
             ++ assertEqual "isInLockoutFrom" [x `elem` l | x <- vertices g]
                  [isInLockoutFrom g x s | x <- vertices g]
      ]
  , test "accessBase = minimal access sets within V_init (3 vertices, 2 colours, cycles allowed)"
      [ accessBaseMatchesDefinition allGraphs3 ]
  , test "accessBase = minimal access sets within V_init (4 vertices, 2 colours, acyclic)"
      [ accessBaseMatchesDefinition allAcyclicGraphs4 ]
  , test "minAccessTo = minimal access sets (4 vertices, 1 colour, cycles allowed)"
      [ forAll [(Shown g, x) | g <- allMonochromeGraphs4, x <- vertices g] $ \(Shown g, x) ->
          assertSetOfSets "minAccessTo" (minimalSets (accessTo g x)) (minAccessTo g x)
      ]
  , test "lockoutBase = minimal lockout sets within V_init (acyclic graphs)"
      [ lockoutBaseMatchesDefinition (filter isAcyclic allGraphs3)
      , lockoutBaseMatchesDefinition allAcyclicGraphs4
      ]
  , test "id-graph algorithms agree with the vertex versions"
      [ forAll [(Shown g, x, s) | g <- allGraphs3, x <- vertices g, s <- subsequences (vertices g)] $
          \(Shown g, x, s) ->
            let ids = vertexToIdMap (vertices g)
                back = idToVertexMap (vertices g)
                ig = toIdGraph ids g
            in assertSetOfSets "access" (accessBase g x s) (getBaseFromIdBase back (accessBaseId ids ig x s))
               ++ assertSetOfSets "lockout" (lockoutBase g x s) (getBaseFromIdBase back (lockoutBaseId ids ig x s))
      ]
  , test "sumThenMin security score = cheapest access set"
      [ forAll [(Shown g, x) | g <- allGraphs3, x <- vertices g] $ \(Shown g, x) ->
          let weight (V c) = fromEnum c - fromEnum 'a' + 1 :: Int
              scheme = sumThenMin (vertices g) weight
          in assertEqual "score" (minimum (map (sum . map weight) (accessTo g x))) (securityScore scheme g x)
      ]
  , test "minimalSets keeps exactly the minimal elements"
      [ forAll (subsequences (powerset "abc")) $ \xss ->
          let m = minimalSets xss
          in assertBool "every set has a subset in the result" (all (\xs -> any (`isSubsetOrEqual` xs) m) xss)
             ++ assertBool "results are pairwise incomparable"
                  (and [not (isProperSubset a b) | a <- m, b <- m])
      ]
  ]

accessBaseMatchesDefinition :: [Graph Char Char] -> Check
accessBaseMatchesDefinition gs =
  forAll [(Shown g, x, s) | g <- gs, x <- vertices g, s <- subsequences (vertices g)] $ \(Shown g, x, s) ->
    assertSetOfSets "accessBase"
      (minimalSets [a | a <- accessTo g x, isSubsetOrEqual a s]) (accessBase g x s)

lockoutBaseMatchesDefinition :: [Graph Char Char] -> Check
lockoutBaseMatchesDefinition gs =
  forAll [(Shown g, x, s) | g <- gs, x <- vertices g, s <- subsequences (vertices g)] $ \(Shown g, x, s) ->
    assertSetOfSets "lockoutBase"
      (minimalSets [l | l <- lockout g x, isSubsetOrEqual l s]) (lockoutBase g x s)

------------------------------------------------------------------------------
-- Known issues in the module (it must not be modified; see README.md)

knownIssues :: Test
knownIssues = group "known issues"
  [ knownFailure "lockoutBase returns a set that does not lock out the vertex (cyclic graph)"
      "lockoutBase disagrees with lockout/lockoutFrom on cyclic graphs"
      -- b needs a; a can be regained through b (colour g) or through c (colour r).
      -- Losing c alone does not lock out b, yet {c} is in the lockout base.
      [ let g = graph "abc" [('a', 'b', 'r'), ('b', 'a', 'g'), ('c', 'a', 'r')] "rg"
        in assertBool "every set of minLockout locks out b"
             (all (isInLockoutFrom g (vc 'b')) (minLockout g (vc 'b')))
      ]
  , knownFailure "lockoutBase misses a minimal lockout set (cyclic graph)"
      "lockoutBase disagrees with lockout/lockoutFrom on cyclic graphs"
      -- b needs a; a needs b and c (same colour). Losing c loses a, hence b.
      [ let g = graph "abc" [('a', 'b', 'r'), ('b', 'a', 'r'), ('c', 'a', 'r')] "r"
        in assertBool "{c} locks out b" (isInLockoutFrom g (vc 'b') [vc 'c'])
           ++ assertSetOfSets "minLockout" [[vc 'a'], [vc 'b'], [vc 'c']] (minLockout g (vc 'b'))
      ]
  , knownFailure "lockoutBase = minimal lockout sets on all 3-vertex graphs"
      "lockoutBase disagrees with lockout/lockoutFrom on cyclic graphs"
      [ lockoutBaseMatchesDefinition allGraphs3 ]
  ]
