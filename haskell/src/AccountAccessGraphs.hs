module AccountAccessGraphs where
-- This file contains the general definitions.
-- There are separate files for the examples and the case study.

import Data.List
import qualified Data.Set as Set
import qualified Data.Map as Map

-- General data types for graphs and scoring schemes
data Vertex a = V a deriving (Eq, Ord, Show)
data Color b = C b deriving (Eq, Ord, Show)
data Edge a b = E (Vertex a) (Vertex a) (Color b) deriving (Show, Eq)
data Graph a b = G [Vertex a] [Edge a b] [Color b] deriving Show
data ScoringScheme a d = ScoringS [Vertex a] (Vertex a -> d) ([d] -> d) ([d] -> d)

data IdGraph b = IdG [Int] [(Int, Int, (Color b))] [Color b]

-- Data types for the attacker attribute scoring scheme
data Location = Rem | Loc deriving (Eq, Ord, Show)
data Skill = NoSkill | SomeSkill | ExpSkill deriving (Eq, Ord, Show)

-- Data type for account importance inconsistency predicate
data Importance = LowImp | MedImp | HighImp deriving (Eq, Ord, Show)

-- For additional scoring schemes for the user study
data Secrecy = NoSecret | Secret deriving (Eq, Ord, Show)


-- Convert strings to vertices and edges
verticesFromStrings :: [[Char]] -> [Vertex [Char]]
verticesFromStrings strings = map (\s -> V s) strings

edgesFromStrings :: [([Char], [Char], Char)] -> [Edge [Char] Char]
edgesFromStrings strings = map (\(s1, s2, c) -> E (V s1) (V s2) (C c)) strings

-- Experimental: Give each vertex a unique id to use in comparisons rather than the string
vertexToIdMap :: Ord a => [Vertex a] -> (Map.Map (Vertex a) Int)
vertexToIdMap vertices = Map.fromList (zip vertices [1..])

idToVertexMap :: Ord a => [Vertex a] -> (Map.Map Int (Vertex a))
idToVertexMap vertices = Map.fromList (zip [1..] vertices)

getVertexId :: Ord a => (Map.Map (Vertex a) Int) -> (Vertex a) -> Int
getVertexId vMap vertex = vMap Map.! vertex

getVertexFromId :: Ord a => (Map.Map Int (Vertex a)) -> Int -> (Vertex a)
getVertexFromId backMap id = backMap Map.! id

getBaseFromIdBase :: Ord a => (Map.Map Int (Vertex a)) -> [[Int]] -> [[Vertex a]]
getBaseFromIdBase backMap idBase = map (\vs -> map (getVertexFromId backMap) vs) idBase

toIdEdge :: Ord a => Ord b => (Map.Map (Vertex a) Int) -> (Edge a b) -> (Int, Int, Color b)
toIdEdge vMap edge = (getVertexId vMap (edgeSource edge), getVertexId vMap (edgeTarget edge), (edgeColor edge))

toIdGraph :: Ord a => Ord b => (Map.Map (Vertex a) Int) -> (Graph a b) -> (IdGraph b)
toIdGraph vMap graph = IdG (map (getVertexId vMap) (vertices graph)) (map (toIdEdge vMap) (edges graph)) (colors graph) 


-- Access the parts of a graph
vertices :: Graph a b -> [Vertex a]
vertices (G vs _ _) = vs

edges :: Graph a b -> [Edge a b]
edges (G _ es _) = es

colors :: Graph a b -> [Color b]
colors (G _ _ cs) = cs

-- Map vertices to Ids for efficiency (no string comparison):
verticesId :: IdGraph b -> [Int]
verticesId (IdG vs _ _) = vs

edgesId :: IdGraph b -> [(Int, Int, Color b)]
edgesId (IdG _ es _) = es

colorsId :: IdGraph b -> [Color b]
colorsId (IdG _ _ cs) = cs

edgeSourceId :: (Int, Int, Color b) -> Int
edgeSourceId (s, _, _) = s

edgeTargetId :: (Int, Int, Color b) -> Int
edgeTargetId (_, t, _) = t

edgeColorId :: (Int, Int, Color b) -> Color b
edgeColorId (_, _, c) = c

-- Access the parts of an edge
edgeSource :: Edge a b -> Vertex a
edgeSource (E s _ _) = s

edgeTarget :: Edge a b -> Vertex a
edgeTarget (E _ t _) = t

edgeColor :: Edge a b -> Color b
edgeColor (E _ _ c) = c


-- Check if only defined colors are used for edges.
-- (areColorsConsistent g) must be true for the other functions to return correct results on g
areColorsConsistent :: Ord b => Graph a b -> Bool
areColorsConsistent (G _ es cs) = isSubsetOrEqual (map edgeColor es) cs

-- In_C in the paper
incoming :: Ord a => Ord b => Graph a b -> Vertex a -> Color b -> [Vertex a]
incoming graph v c = [v' | v' <- (vertices graph), elem (E v' v c) (edges graph)]


hasIncomingEdge :: Ord a => Ord b => Graph a b -> Vertex a -> Bool
hasIncomingEdge graph v = not (null [e | e <- edges graph, edgeTarget e == v])

colorsWithIncomingEdges :: Ord a => Ord b => Graph a b -> Vertex a -> [Color b]
colorsWithIncomingEdges graph v = [c | c <- (colors graph), hasIncomingEdgeOfColor graph v c]



-- Definitions from Section 3. Access sets
-- See Appendix B for details on the algorithms

-- Compute accessFrom as the least fixpoint of accessFromStep
accessFrom :: Ord a => Ord b => Graph a b -> [Vertex a] -> [Vertex a]
accessFrom graph vs
   | ((accessFromStep graph vs) == vs) = vs
   | otherwise = (accessFrom graph (accessFromStep graph vs))

accessFromStep :: Ord a => Ord b => Graph a b -> [Vertex a] -> [Vertex a]
accessFromStep graph vs = [v | v <- (vertices graph), (elem v vs) || 
    or( map (\c-> coversNonemptyInC graph c vs v) (colors graph)) ]

-- Is v accessible from V?
isAccessibleFrom :: Ord a => Ord b => Graph a b -> Vertex a -> [Vertex a] -> Bool
isAccessibleFrom graph v vs
    | elem v vs = True
    | (vsOneStep /= vs) = isAccessibleFrom graph v vsOneStep
    | otherwise = False
    where vsOneStep = (accessFromStep graph vs)

accessTo :: Ord a => Ord b => Graph a b -> Vertex a -> [[Vertex a]]
accessTo graph v = [vs | vs <- powerset (vertices graph), isAccessibleFrom graph v vs]

accessBase :: Ord a => Ord b => Graph a b -> Vertex a -> [Vertex a] -> [[Vertex a]]
accessBase = newAccessSets

newAccessSets :: Ord a => Ord b => Graph a b -> Vertex a -> [Vertex a] -> [[Vertex a]]
newAccessSets graph v vsInit
    | (not (hasIncomingEdge graph v)) && (elem v vsInit) = [[v]]
    | (not (hasIncomingEdge graph v)) && (not (elem v vsInit)) = []
    | (hasIncomingEdge graph v) && (elem v vsInit) = minimalSets (unionListOfLists [accessBasePartForColor reducedGraph v vsInit c | c <- (colorsWithIncomingEdges reducedGraph v)] ++ [[v]])
    | (hasIncomingEdge graph v) && (not (elem v vsInit)) = minimalSets (unionListOfLists [accessBasePartForColor reducedGraph v vsInit c | c <- (colorsWithIncomingEdges reducedGraph v)])
    where outgoingEdges = [e | e <- (edges graph), (edgeSource e) == v]
          sameColorAndTargetAsOutgoingEdges = [e | e <- (edges graph), (elem ((edgeTarget e), (edgeColor e)) (map (\e' -> (edgeTarget e', edgeColor e')) outgoingEdges)  )]
          reducedGraph = removeEdges (outgoingEdges ++ sameColorAndTargetAsOutgoingEdges) graph

accessBasePartForColor :: Ord a => Ord b => Graph a b -> Vertex a -> [Vertex a] -> Color b -> [[Vertex a]] 
accessBasePartForColor graph v vsInit c = accessBasePartForIncomingSet graph v vsInit (incoming graph v c)

accessBasePartForIncomingSet :: Ord a => Ord b => Graph a b -> Vertex a -> [Vertex a] -> [Vertex a] -> [[Vertex a]] 
accessBasePartForIncomingSet graph v vsInit incomingSet = unionOfCombinations (map (\v -> newAccessSets graph v vsInit) incomingSet)


-- Map vertices to ids for efficiency (not having to compare strings), these functions work on a graph with Ids:

accessBaseId :: Ord a => Ord b => (Map.Map (Vertex a) Int) -> IdGraph b -> (Vertex a) -> [Vertex a] -> [[Int]]
accessBaseId vMap idGraph v vsInit = newAccessSetsId idGraph (getVertexId vMap v) (map (getVertexId vMap) vsInit)

newAccessSetsId :: Ord b => IdGraph b -> Int -> [Int] -> [[Int]]
newAccessSetsId graph v vsInit
    | (not (hasIncomingEdgeId graph v)) && (elem v vsInit) = [[v]]
    | (not (hasIncomingEdgeId graph v)) && (not (elem v vsInit)) = []
    | (hasIncomingEdgeId graph v) && (elem v vsInit) = minimalSets (unionListOfLists [accessBasePartForColorId reducedGraph v vsInit c | c <- (colorsWithIncomingEdgesId reducedGraph v)] ++ [[v]])
    | (hasIncomingEdgeId graph v) && (not (elem v vsInit)) = minimalSets (unionListOfLists [accessBasePartForColorId reducedGraph v vsInit c | c <- (colorsWithIncomingEdgesId reducedGraph v)])
    where outgoingEdges = [e | e <- (edgesId graph), (edgeSourceId e) == v]
          sameColorAndTargetAsOutgoingEdges = [e | e <- (edgesId graph), (elem ((edgeTargetId e), (edgeColorId e)) (map (\e' -> (edgeTargetId e', edgeColorId e')) outgoingEdges)  )]
          reducedGraph = removeEdgesId (outgoingEdges ++ sameColorAndTargetAsOutgoingEdges) graph

accessBasePartForColorId :: Ord b => IdGraph b -> Int -> [Int] -> Color b -> [[Int]] 
accessBasePartForColorId graph v vsInit c = accessBasePartForIncomingSetId graph v vsInit (incomingId graph v c)

accessBasePartForIncomingSetId :: Ord b => IdGraph b -> Int -> [Int] -> [Int] -> [[Int]] 
accessBasePartForIncomingSetId graph v vsInit incomingSet = unionOfCombinations (map (\v -> newAccessSetsId graph v vsInit) incomingSet)

colorsWithIncomingEdgesId :: Ord b => IdGraph b -> Int -> [Color b]
colorsWithIncomingEdgesId graph v = [c | c <- (colorsId graph), hasIncomingEdgeOfColorId graph v c]

hasIncomingEdgeOfColorId :: Ord b => IdGraph b -> Int -> Color b -> Bool
hasIncomingEdgeOfColorId graph v c = not (null (incomingId graph v c))









minAccessTo :: Ord a => Ord b => Graph a b -> Vertex a -> [[Vertex a]]
minAccessTo graph v = accessBase graph v (vertices graph)


verticesWithEdgesTo :: Ord a => Ord b => Graph a b -> Vertex a -> [Vertex a]
verticesWithEdgesTo graph v = [v' | v' <- (vertices graph), or (map (\c -> elem (E v' v c) (edges graph)) (colors graph))]

reachableVertices :: Ord a => Ord b => Graph a b -> [Vertex a] -> [Vertex a]
reachableVertices graph vs
    | vs == (reachableStep graph vs) = vs
    | otherwise = reachableVertices graph (reachableStep graph vs)

reachableStep :: Ord a => Ord b => Graph a b -> [Vertex a] -> [Vertex a]
reachableStep graph vs = [v | v <- (vertices graph), (elem v vs) || (elem v (unionListOfLists [verticesWithEdgesTo graph v | v <- vs]))]

-- Definitions from Section 5. Lockout sets

lockoutFrom :: Ord a => Ord b => Graph a b -> [Vertex a] -> [Vertex a]
lockoutFrom graph vs
   | ((lockoutFromStep graph vs) == vs) = vs
   | otherwise = (lockoutFrom graph (lockoutFromStep graph vs))

lockoutFromStep :: Ord a => Ord b => Graph a b -> [Vertex a] -> [Vertex a]
lockoutFromStep graph vs = [v | v <- (vertices graph), (elem v vs) || 
    (or (map (\c -> hasIncomingEdgeOfColor graph v c) (colors graph)) && 
        and( map (\c-> intersectsInCifNonempty graph c vs v) (colors graph))) ]

-- Is v in lockoutFrom V?
isInLockoutFrom :: Ord a => Ord b => Graph a b -> Vertex a -> [Vertex a] -> Bool
isInLockoutFrom graph v vs
    | elem v vs = True
    | (vsOneStep /= vs) = isInLockoutFrom graph v vsOneStep
    | otherwise = False
    where vsOneStep = (lockoutFromStep graph vs)


lockout :: Ord a => Ord b => Graph a b -> Vertex a -> [[Vertex a]]
lockout graph v = [vs | vs <- powerset (vertices graph), (isInLockoutFrom graph v vs)]

lockoutBase :: Ord a => Ord b => Graph a b -> Vertex a -> [Vertex a] -> [[Vertex a]]
lockoutBase = newLockoutSets

newLockoutSets :: Ord a => Ord b => Graph a b -> Vertex a -> [Vertex a] -> [[Vertex a]]
newLockoutSets graph v vsInit
    | (not (hasIncomingEdge graph v)) && (elem v vsInit) = [[v]]
    | (not (hasIncomingEdge graph v)) && (not (elem v vsInit)) = []
    | (hasIncomingEdge graph v) && (elem v vsInit) =  minimalSets (unionListOfLists [lockoutBasePartForOneOfEachColorSet reducedGraph v vsInit set | set <- takeOneOfEach (incomingEdgeSets reducedGraph v)] ++ [[v]])
    | (hasIncomingEdge graph v) && (not (elem v vsInit)) = minimalSets (unionListOfLists [lockoutBasePartForOneOfEachColorSet reducedGraph v vsInit set | set <- takeOneOfEach (incomingEdgeSets reducedGraph v)])
    where outgoingEdges = [e | e <- (edges graph), (edgeSource e) == v]
          sameColorAndTargetAsOutgoingEdges = [e | e <- (edges graph), (elem ((edgeTarget e), (edgeColor e)) (map (\e' -> (edgeTarget e', edgeColor e')) outgoingEdges)  )]
          reducedGraph = removeEdges (outgoingEdges ++ sameColorAndTargetAsOutgoingEdges) graph

incomingEdgeSets :: Ord a => Ord b => Graph a b -> Vertex a -> [[Vertex a]]
incomingEdgeSets graph v = [incoming graph v c | c <- colors graph, not (null (incoming graph v c)) ]

lockoutBasePartForOneOfEachColorSet :: Ord a => Ord b => Graph a b -> Vertex a -> [Vertex a] -> [Vertex a] -> [[Vertex a]] 
lockoutBasePartForOneOfEachColorSet graph v vsInit oneOfEachColorSet = unionOfCombinations (map (\v -> newLockoutSets graph v vsInit) oneOfEachColorSet)


-- Map vertices to ids for efficiency (not having to compare strings), these functions work on a graph with Ids:
lockoutBaseId :: Ord a => Ord b => (Map.Map (Vertex a) Int) -> IdGraph b -> (Vertex a) -> [Vertex a] -> [[Int]]
lockoutBaseId vMap idGraph v vsInit = newLockoutSetsId idGraph (getVertexId vMap v) (map (getVertexId vMap) vsInit)

newLockoutSetsId :: Ord b => IdGraph b -> Int -> [Int] -> [[Int]]
newLockoutSetsId graph v vsInit
    | (not (hasIncomingEdgeId graph v)) && (elem v vsInit) = [[v]]
    | (not (hasIncomingEdgeId graph v)) && (not (elem v vsInit)) = []
    | (hasIncomingEdgeId graph v) && (elem v vsInit) =  minimalSets (unionListOfLists [lockoutBasePartForOneOfEachColorSetId reducedGraph v vsInit set | set <- takeOneOfEach (incomingEdgeSetsId reducedGraph v)] ++ [[v]])
    | (hasIncomingEdgeId graph v) && (not (elem v vsInit)) = minimalSets (unionListOfLists [lockoutBasePartForOneOfEachColorSetId reducedGraph v vsInit set | set <- takeOneOfEach (incomingEdgeSetsId reducedGraph v)])
    where outgoingEdges = [e | e <- (edgesId graph), (edgeSourceId e) == v]
          sameColorAndTargetAsOutgoingEdges = [e | e <- (edgesId graph), (elem ((edgeTargetId e), (edgeColorId e)) (map (\e' -> (edgeTargetId e', edgeColorId e')) outgoingEdges)  )]
          reducedGraph = removeEdgesId (outgoingEdges ++ sameColorAndTargetAsOutgoingEdges) graph

removeEdgesId :: Ord b => [(Int, Int, Color b)] -> IdGraph b -> IdGraph b
removeEdgesId edgesToRemove graph = IdG (verticesId graph) [e | e <- (edgesId graph), not (elem e edgesToRemove)] (colorsId graph)

hasIncomingEdgeId :: Ord b => IdGraph b -> Int -> Bool
hasIncomingEdgeId graph v = not (null [e | e <- edgesId graph, edgeTargetId e == v])

incomingEdgeSetsId :: Ord b => IdGraph b -> Int -> [[Int]]
incomingEdgeSetsId graph v = [incomingId graph v c | c <- colorsId graph, not (null (incomingId graph v c)) ]

incomingId :: Ord b => IdGraph b -> Int -> Color b -> [Int]
incomingId graph v c = [v' | v' <- (verticesId graph), elem (v', v, c) (edgesId graph)]

lockoutBasePartForOneOfEachColorSetId :: Ord b => IdGraph b -> Int -> [Int] -> [Int] -> [[Int]] 
lockoutBasePartForOneOfEachColorSetId graph v vsInit oneOfEachColorSet = unionOfCombinations (map (\v -> newLockoutSetsId graph v vsInit) oneOfEachColorSet)



minLockout :: Ord a => Ord b => Graph a b -> Vertex a -> [[Vertex a]]
minLockout graph v = lockoutBase graph v (vertices graph)


-- Helper functions
hasIncomingEdgeOfColor :: Ord a => Ord b => Graph a b -> Vertex a -> Color b -> Bool
hasIncomingEdgeOfColor graph v c = not (null (incoming graph v c))

-- Helper function for access from. Checks if vs contains all vertices that
-- have an incoming edge to v of color c, and there is at least one such incoming edge
coversNonemptyInC :: Ord a => Ord b => Graph a b -> Color b -> [Vertex a] -> Vertex a -> Bool
coversNonemptyInC graph c vs v =  (hasIncomingEdgeOfColor graph v c) && 
    (isSubsetOrEqual (incoming graph v c) vs)

-- Helper function for lockout from. Checks if vs1 contains at least one vertex that
-- has an incoming edge to v of color c, or there are no such incoming edges
intersectsInCifNonempty :: Ord a => Ord b => Graph a b -> Color b -> [Vertex a] -> Vertex a -> Bool
intersectsInCifNonempty graph c vs v =  (not (hasIncomingEdgeOfColor graph v c)) 
    || (intersectionNonempty (incoming graph v c) vs)


-- Scoring Scheme Definitions from Sections 4 and 5.

-- General Definitions

-- V_init
vsInit :: ScoringScheme a d -> [Vertex a]
vsInit (ScoringS vs _ _ _) = vs

-- Init
initialScore :: ScoringScheme a d -> (Vertex a -> d)
initialScore (ScoringS _ i _ _) = i

eval :: ScoringScheme a d -> ([d] -> d)
eval (ScoringS _ _ ev _) = ev

evalSet :: ScoringScheme a d -> [Vertex a] -> d
evalSet s vs = (eval s) (map (initialScore s) vs)

combine :: ScoringScheme a d -> ([d] -> d)
combine (ScoringS _ _ _ comb) = comb

securityScore :: Ord a => Ord b => ScoringScheme a d -> Graph a b -> Vertex a -> d
securityScore s graph v = scoreFromBase s (accessBase graph v (vsInit s))

-- From Section 5: Recoverability score is based on lockoutBase rather than accessBase
recoverabilityScore :: Ord a => Ord b => ScoringScheme a d -> Graph a b -> Vertex a -> d
recoverabilityScore s graph v = scoreFromBase s (lockoutBase graph v (vsInit s))

scoreFromBase :: Ord a => ScoringScheme a d -> [[Vertex a]] -> d
scoreFromBase s base = (combine s) (map (evalSet s) base)

-- Scoring Scheme Instantiations from Section 4.

-- SumThenMin (Section 4.1)
sumThenMin :: Num d => Ord d => [Vertex a] -> (Vertex a -> d) -> ScoringScheme a d
sumThenMin vsInit initialScore = ScoringS vsInit initialScore sum minimum 

-- Sets of Multisets (Section 4.3)
setsOfMultisets :: Num d => Ord d => [Vertex a] -> (Vertex a -> [[d]]) -> ScoringScheme a [[d]]
setsOfMultisets vsInit initialScore = ScoringS vsInit initialScore distributedProduct minimalOfUnion

distributedProductOfTwo :: [[a]] -> [[a]] -> [[a]]
distributedProductOfTwo s1 s2 = [m ++ n | m <- s1, n <- s2]

distributedProduct :: [[[a]]] -> [[a]]
distributedProduct = foldr distributedProductOfTwo [[]]

minimalOfUnion :: Ord a => [[[a]]] -> [[a]]
minimalOfUnion s = minimal (unionListOfLists s)

minimal :: Ord a => [[a]] -> [[a]]
minimal xss = [xs | xs <- xss, not (or (map (\ys -> multisetStrictlyLess ys xs) xss))]

setOfMultisetsLess :: Ord a => [[a]] -> [[a]] -> Bool
setOfMultisetsLess xss yss = and (map (\ys -> (or (map (\xs -> multisetLess xs ys) xss))) yss)

multisetLess :: Ord a => [a] -> [a] -> Bool
-- "There exists an indexing such that..." -> means we must try all possible indexings (permutations)
multisetLess xs ys = 
    let listsOfPairs = [pairsFromTwoLists pXs pYs | pXs <- permutations xs, pYs <- permutations ys] in
    (length xs) <= (length ys) && or [and (map (\(x, y) -> x <= y) singleListOfPairs) | singleListOfPairs <- listsOfPairs]

multisetStrictlyLess :: Ord a => [a] -> [a] -> Bool
multisetStrictlyLess xs ys = ((sort xs) /= (sort ys)) && multisetLess xs ys


-- Attribute Tuples (Section 4.4)
attributeTuples :: [Vertex a] -> (Vertex a -> [(Location, Skill)]) -> ScoringScheme a [(Location, Skill)]
attributeTuples vsInit initialScore = ScoringS vsInit initialScore compMaxTuples minimalOfUnionTuples

tupleLess :: (Location, Skill) -> (Location, Skill) -> Bool
tupleLess (loc1, sk1) (loc2, sk2) = (loc1 <= loc2) && (sk1 <= sk2)

tupleStrictlyLess :: (Location, Skill) -> (Location, Skill) -> Bool
tupleStrictlyLess t u = (t /= u) && tupleLess t u

setOfTuplesLess :: [(Location, Skill)] -> [(Location, Skill)] -> Bool
setOfTuplesLess ts us = and (map (\u -> (or (map (\t -> tupleLess t u) ts))) us)

compMaxTuples :: [[(Location, Skill)]] -> [(Location, Skill)]
compMaxTuples m = [foldr compMaxTwoTuples (Rem, NoSkill) (unionListOfLists m)] 

compMaxTwoTuples :: (Location, Skill) -> (Location, Skill) -> (Location, Skill)
compMaxTwoTuples (loc1, sk1) (loc2, sk2) = (max loc1 loc2, max sk1 sk2)

minimalTuples :: [(Location, Skill)] -> [(Location, Skill)]
minimalTuples ts = [t | t <- ts, not (or (map (\tprime -> tupleStrictlyLess tprime t) ts))]

minimalOfUnionTuples :: [[(Location, Skill)]] -> [(Location, Skill)]
minimalOfUnionTuples s = minimalTuples (unionListOfLists s)



-- Additional scoring schemes for user study
secrecyScoringScheme :: [Vertex a] -> (Vertex a -> Secrecy) -> ScoringScheme a Secrecy
secrecyScoringScheme vsInit initialScore = ScoringS vsInit initialScore maximum minimum

locationScoringScheme :: [Vertex a] -> (Vertex a -> Location) -> ScoringScheme a Location
locationScoringScheme vsInit initialScore = ScoringS vsInit initialScore maximum minimum







-- Definitions from Section 6 (Predicates)
hasBackdoor :: Ord a => Ord b => Ord d => Graph a b -> ScoringScheme a d -> [Edge a b] -> (d -> d -> Bool) -> Vertex a -> Bool
hasBackdoor graph s erec scoreLessOrEqual v =
    let s1 = (securityScore s graph v)
        s2 = (securityScore s (removeEdges erec graph) v) in
     hasBackdoorFromScores s1 s2 scoreLessOrEqual

hasBackdoorFromScores :: Ord d => d -> d -> (d -> d -> Bool) -> Bool
hasBackdoorFromScores s1 s2 scoreLessOrEqual = (scoreLessOrEqual s1 s2) && (s1 /= s2)

ineffectiveRec :: Ord a => Ord b => Ord d => Graph a b -> ScoringScheme a d -> [Edge a b] -> (d -> d -> Bool) -> Vertex a -> Bool
ineffectiveRec graph s erec scoreLessOrEqual v =
    let s1 = (recoverabilityScore s graph v)
        s2 = (recoverabilityScore s (removeEdges erec graph) v) in
     (ineffectiveRecFromScores s1 s2 scoreLessOrEqual)

ineffectiveRecFromScores :: Ord d => d -> d -> (d -> d -> Bool) -> Bool
ineffectiveRecFromScores s1 s2 scoreLessOrEqual = (scoreLessOrEqual s1 s2)

removeEdges :: Ord a => Ord b => [Edge a b] -> Graph a b -> Graph a b
removeEdges edgesToRemove graph = G (vertices graph) [e | e <- (edges graph), not (elem e edgesToRemove)] (colors graph)

inconsistent :: Ord a => Ord b => Ord d => Ord i => Graph a b -> ScoringScheme a d -> (Vertex a -> i) -> Vertex a -> Vertex a -> (d -> d -> Bool) -> Bool -> Bool
inconsistent graph s importance v1 v2 scoreLessOrEqual security
    | security = inconsistentFromScores importance v1 v2 (securityScore s graph v1) (securityScore s graph v2) scoreLessOrEqual
    | otherwise = inconsistentFromScores importance v1 v2 (recoverabilityScore s graph v1) (recoverabilityScore s graph v2) scoreLessOrEqual

inconsistentFromScores :: Ord d => Ord i => (Vertex a -> i) -> Vertex a -> Vertex a -> d -> d -> (d -> d -> Bool) -> Bool
inconsistentFromScores importance v1 v2 s1 s2 scoreLessOrEqual = ((importance v1) > (importance v2)) && (scoreLessOrEqual s1 s2)


-- Predicates defined directly over access/lockout bases

-- If the access bases of a vertex and its full version are equal, then the additional credential does not provide extra security
accessBasesEqual :: Ord a => Ord b => Graph a b -> [Vertex a] -> Vertex a -> Vertex a -> Bool
accessBasesEqual graph vsInit v1 v2 = haveSameElements (accessBase graph v1 vsInit) (accessBase graph v2 vsInit)

-- If the lockout base of a vertex is equal when removing the recovery edges, then its recovery method/s is/are redundant
redundantRecovery :: Ord a => Ord b => Graph a b -> [Vertex a] -> [Edge a b] -> Vertex a -> Bool
redundantRecovery graph vsInit erec v = haveSameElements (lockoutBase graph v vsInit) (lockoutBase (removeEdges erec graph) v vsInit)


-- Other functions not directly in paper

maxThenMin :: Num d => Ord d => [Vertex a] -> (Vertex a -> d) -> ScoringScheme a d
maxThenMin vsInit initialScore = ScoringS vsInit initialScore maximum minimum 

-- Simple attacker models are just maxThenMin, where 1 = not vulnerable, 0 = vulnerable
-- (since we want "not vulnerable" > "vulnerable")
pwdAttacker :: Num d => Ord d => [Vertex a] -> (Vertex a -> d) -> ScoringScheme a d
pwdAttacker = maxThenMin

deviceStealAttacker :: Num d => Ord d => [Vertex a] -> (Vertex a -> d) -> ScoringScheme a d
deviceStealAttacker = maxThenMin

simPortAttacker :: Num d => Ord d => [Vertex a] -> (Vertex a -> d) -> ScoringScheme a d
simPortAttacker = maxThenMin

weakSecretsAttacker :: Num d => Ord d => [Vertex a] -> (Vertex a -> d) -> ScoringScheme a d
weakSecretsAttacker = maxThenMin

-- Attacker hierarchy is also just maxThenMin, with the following semantics:
-- 0: weak secret (security questions, pattern to draw...), 1: passwords or SMS, 2: must be local (device), 3: high assurance (inPerson, ...)
attackerHierarchy :: Num d => Ord d => [Vertex a] -> (Vertex a -> d) -> ScoringScheme a d
attackerHierarchy = maxThenMin


-- Set helper functions

isSubsetOrEqual :: Ord a => [a] -> [a] -> Bool
isSubsetOrEqual [] ys = True
isSubsetOrEqual (x:xs) [] = False
isSubsetOrEqual (x:xs) ys = (elem x ys) && (isSubsetOrEqual xs ys)

isProperSubset :: Ord a => [a] -> [a] -> Bool
isProperSubset xs ys
    | (length xs) >= (length ys) = False
    | otherwise = (isSubsetOrEqual xs ys) && (xs /= ys)

containsProperSubset :: Ord a => [a] -> [[a]] -> Bool
containsProperSubset xs yss = or (map (\ys -> isProperSubset ys xs) yss)

intersectionNonempty :: Ord a => [a] -> [a] -> Bool
intersectionNonempty [] ys = False
intersectionNonempty (x:xs) ys = (elem x ys) || (intersectionNonempty xs ys)

properSubsets :: Ord a => [a] -> [[a]]
properSubsets xs = [xs' | xs' <- powerset xs, xs' /= xs]

powerset :: [a] -> [[a]]
powerset [] = [[]]
powerset (x:xs) = map (x:) (powerset xs) ++ powerset xs

nElementSets :: [[a]] -> Int -> [[a]]
nElementSets xss n = [xs | xs <- xss, (length xs) == n]

appendAll :: [[a]] -> [a]
appendAll xss = foldr (++) [] xss

unionListOfLists :: Ord a => [[a]] -> [a]
unionListOfLists xss = removeDuplicates (appendAll xss)

pairsFromTwoLists :: [a] -> [a] -> [(a, a)]
-- Takes two lists xs and ys and an element e, returns pairs of elements (x1, y1), ... (x_k, y_k),
-- where k is the length of the smaller list
pairsFromTwoLists (x:xs) (y:ys) = (x, y):(pairsFromTwoLists xs ys)
pairsFromTwoLists [] _ = []
pairsFromTwoLists _ [] = []

minimalSets :: (Ord a) => [[a]] -> [[a]]
minimalSets xss = [xs | xs <- xss, not (or (map (\ys -> isProperSubset ys xs) xss))]

unionOfCombinationsTwo :: Ord a => [[a]] -> [[a]] -> [[a]]
unionOfCombinationsTwo xss yss = [(union xs ys) | xs <- xss, ys <- yss]

unionOfCombinations :: Ord a => [[[a]]] -> [[a]]
unionOfCombinations = foldr unionOfCombinationsTwo [[]]

takeOneOfEach :: [[a]] -> [[a]]
takeOneOfEach [] = []
takeOneOfEach [xs] = transpose [xs]
takeOneOfEach (xs:xss) = if (null xs) then [] else (map (x:) (takeOneOfEach xss)) ++ (takeOneOfEach ((tail xs):xss)) where x = head xs

haveSameElements :: (Ord a) => [a] -> [a] -> Bool
haveSameElements xs ys = null (xs \\ ys) && null (ys \\ xs)

removeDuplicates :: Ord a => [a] -> [a]
removeDuplicates = Set.toList . Set.fromList