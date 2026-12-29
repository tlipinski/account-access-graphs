-- | The analysis that the web page reports, in a form that both the page and
-- the annotated drawing ('AccountGraphDot.renderAnalysedDot') use.
module AccountGraphAnalysis
  ( AccountReport (..)
  , CredentialReport (..)
  , AttackerReport (..)
  , analyseAccounts
  , analyseCredentials
  , analyseAttackers
  , allAttackers
  , isBackdoorFor
  , enoughAlone
  , accounts
  , hasCycle
  , onCycle
  , normaliseBase
  ) where

import AccountAccessGraphs
import AccountGraphFile
import AccountGraphLockout

import Data.List (nub, sort, sortOn)

-- | The analysis of one account (see 'accounts'). Bases are
-- normalised with 'normaliseBase'.
data AccountReport = AccountReport
  { arAccount   :: Vertex String
  , arAccess    :: [[Vertex String]]
    -- ^ the access base
  , arViaRecovery :: [[Vertex String]]
    -- ^ the sets of the access base that need a recovery edge (of any
    -- account): they are not in the access base of the graph without E_rec
  , arLockout   :: [[Vertex String]]
    -- ^ the lockout base ('coldLockoutBase', correct on cycles too): the
    -- minimal sets of V_init whose loss leaves no way in. @[[]]@ if the
    -- account has no access from V_init
  , arRecoveryRedundant :: Maybe Bool
    -- ^ for accounts with their own recovery edges: does removing them leave
    -- the lockout base unchanged ('coldRedundantRecovery')?
  , arBackdoorFor :: [String]
    -- ^ the attackers for whom recovery is a backdoor into the account
    -- ('isBackdoorFor')
  , arEnoughAlone :: [(Vertex String, [Vertex String])]
    -- ^ 'enoughAlone': the vertices that are enough to get into the account,
    -- each with what the account asks for besides it, which adds nothing
  , arTakeover :: [Vertex String]
    -- ^ the other accounts that somebody who takes over this one gets into,
    -- however they did it and with nothing else, in vertex order
  , arTakeoverViaRecovery :: [Vertex String]
    -- ^ those of 'arTakeover' that they get into only through recovery edges
    -- ('isBackdoorFor')
  } deriving (Eq, Show)

-- | What a single initial vertex does on its own.
data CredentialReport = CredentialReport
  { crCredential :: Vertex String
  , crOpens      :: [Vertex String]
    -- ^ accounts it gives access to on its own (its singleton is in their
    -- access base)
  , crLocksOut   :: [Vertex String]
    -- ^ accounts that are locked out when it alone is lost (its singleton is
    -- in their lockout base); accounts without access are left out
  } deriving (Eq, Show)

-- | What an attacker (of the file, or one a kind brings) gets into.
data AttackerReport = AttackerReport
  { atName      :: String
  , atHolds     :: [Vertex String]
  , atGetsInto  :: [Vertex String]
    -- ^ the accounts they get into, in vertex order, without those they hold
  , atBackdoors :: [Vertex String]
    -- ^ the accounts of 'atGetsInto' that they get into only through
    -- recovery edges ('isBackdoorFor')
  , atRecoveryUsed :: [(Vertex String, [Vertex String])]
    -- ^ the recovery definitions (target, sources) into those accounts whose
    -- sources they all get hold of without getting into the target first:
    -- the ways in to look at. On a cycle of recovery ways, a from b, b from
    -- a and b from s, with s held, (b, [s]) and (a, [b]) are listed, but not
    -- (b, [a]).
  , atFrom :: Maybe String
    -- ^ for an attacker that a kind brings ('allAttackers'), how they get
    -- what they hold, e.g. @gets every password@; 'Nothing' for an
    -- attacker of the file
  } deriving (Eq, Show)

-- | Recovery is a backdoor into @v@ for an attacker who holds @held@: they get
-- into @v@, but would not without the recovery edges @erec@ (of any account).
--
-- This is 'hasBackdoor' from the paper (Section 6) with an attacker model in
-- the style of 'pwdAttacker': score 0 for what the attacker holds, 1 for the
-- rest, combined with 'maxThenMin'. With @held@ a subset of V_init, both agree
-- (the tests check this on every small graph), but this version needs no
-- V_init, and it does not throw where 'maxThenMin' would, on accounts without
-- access.
isBackdoorFor :: (Ord a, Ord b) => Graph a b -> [Edge a b] -> [Vertex a] -> Vertex a -> Bool
isBackdoorFor g erec held v =
  v `elem` accessFrom g held && v `notElem` accessFrom (removeEdges erec g) held

-- | What the account @v@ asks for in vain: pairs @(u, rest)@ where @u@ is a
-- source of every definition of @v@, recovery included, so there is no way
-- into @v@ without @u@, and @v@ has the same access base as @u@, so there is
-- no way into @u@ that does not lead on into @v@. The @rest@, the other
-- sources of the definitions, adds nothing: whoever gets @u@ gets @v@.
--
-- This is the paper's comparison of access bases, which the Java front end
-- ran on its @X_full@ vertices (an account plus the extra credentials for,
-- say, transfers): give the account @transfer@ the way @bank@ + @card@, and
-- @(bank, [card])@ says that the card adds nothing. Pairs with an empty
-- @rest@, and accounts without access, are left out.
enoughAlone :: (Ord a, Ord b) => Graph a b -> [Vertex a] -> Vertex a -> [(Vertex a, [Vertex a])]
enoughAlone g vInit v
  | null base = []
  | otherwise =
      [ (u, rest)
      | u <- needed
      , let rest = nub [s | d <- definitions, s <- d, s /= u]
      , not (null rest)
      , baseOf u == base ]
  where
    definitions =
      [ [edgeSource e | e <- edges g, edgeTarget e == v, edgeColor e == c]
      | c <- nub [edgeColor e | e <- edges g, edgeTarget e == v] ]
    needed = case definitions of
      [] -> []
      d : ds -> nub [u | u <- d, all (u `elem`) ds]
    baseOf x = nub (sort (map (nub . sort) (accessBase g x vInit)))
    base = baseOf v

-- | The accounts: the vertices with incoming edges and without a kind, in
-- vertex order.
accounts :: AccountGraph -> [Vertex String]
accounts ag = [x | x <- vertices g, hasIncomingEdge g x, kindOf ag x == Nothing]
  where g = agGraph ag

-- | The attackers of the file, then those that kinds bring, from the
-- attacker models of the paper:
--
-- * @phisher@ gets every password (@pwdAttacker@);
-- * @simswap@ every @sms@ vertex (@simPortAttacker@);
-- * @guesser@ every weak secret (@weakSecretsAttacker@);
-- * @remote@ all of these together: whoever scores at most 1 in
--   @attackerHierarchy@, which needs nothing physical. This finds a recovery
--   by password and SMS that bypasses a security key, which none of the
--   three above gets through alone. Left out if it would hold the things of
--   one kind only and so repeat one of them;
-- * @thief-NAME@ the device NAME. Unlike @deviceStealAttacker@, which takes
--   all devices at once, there is one thief for each device.
--
-- An attacker of the file with the same name replaces the one a kind brings.
-- Result: name, what they hold, and the 'atFrom' description.
allAttackers :: AccountGraph -> [(String, [Vertex String], Maybe String)]
allAttackers ag =
  [(a, held, Nothing) | (a, held) <- agAttackers ag]
  ++ [ (a, held, Just from)
     | (a, held, from) <- builtIn, not (null held), a `notElem` map fst (agAttackers ag) ]
  where
    ofKind k = [x | (x, k') <- agKinds ag, k' == k]
    remote = map ofKind [Password, Sms, WeakSecret]
    builtIn =
      [ ("phisher", ofKind Password, "gets every password")
      , ("simswap", ofKind Sms, "gets every sms")
      , ("guesser", ofKind WeakSecret, "gets every secret") ]
      ++ [ ("remote", concat remote, "gets every password, sms and secret")
         | length (filter (not . null) remote) > 1 ]
      ++ [("thief-" ++ n, [V n], "steals the device") | V n <- ofKind Device]

analyseAccounts :: AccountGraph -> [AccountReport]
analyseAccounts ag = map report (accounts ag)
  where
    g = agGraph ag
    vInit = initOrRoots ag
    loginOnly = removeEdges (agRecovery ag) g
    report x =
      let access = normaliseBase (accessBase g x vInit)
          login = normaliseBase (accessBase loginOnly x vInit)
          own = [e | e <- agRecovery ag, edgeTarget e == x]
          reach = accessFrom g [x]
          takeover = [y | y <- accounts ag, y /= x, y `elem` reach]
      in AccountReport
           { arAccount = x
           , arAccess = access
           , arViaRecovery = [s | s <- access, s `notElem` login]
           , arLockout = normaliseBase (minimalTransversals access)
           , arRecoveryRedundant =
               if null own then Nothing else Just (coldRedundantRecovery g vInit own x)
           , arBackdoorFor = [a | (a, held, _) <- allAttackers ag, isBackdoorFor g (agRecovery ag) held x]
           , arEnoughAlone = enoughAlone g vInit x
           , arTakeover = takeover
           , arTakeoverViaRecovery = [y | y <- takeover, isBackdoorFor g (agRecovery ag) [x] y]
           }

-- | For every initial vertex, the accounts it opens or locks out on its own.
-- An account is not listed for itself.
analyseCredentials :: AccountGraph -> [AccountReport] -> [CredentialReport]
analyseCredentials ag reports =
  [ CredentialReport
      { crCredential = c
      , crOpens = [arAccount r | r <- reports, arAccount r /= c, [c] `elem` arAccess r]
      , crLocksOut = [ arAccount r | r <- reports, arAccount r /= c, not (null (arAccess r))
                     , [c] `elem` arLockout r ]
      }
  | c <- initOrRoots ag ]

-- | For every attacker of 'allAttackers', in order, what they get into and
-- through which recovery definitions.
analyseAttackers :: AccountGraph -> [AttackerReport]
analyseAttackers ag = map report (allAttackers ag)
  where
    g = agGraph ag
    report (a, held, from) =
      let reach = accessFrom g held
          into = [x | x <- accounts ag, x `elem` reach, x `notElem` held]
          backdoors = [x | x <- into, isBackdoorFor g (agRecovery ag) held x]
      in AttackerReport
           { atName = a
           , atFrom = from
           , atHolds = held
           , atGetsInto = into
           , atBackdoors = backdoors
           , atRecoveryUsed =
               [ (t, sources)
               | (t, c) <- nub [(edgeTarget e, edgeColor e) | e <- agRecovery ag]
               , t `elem` backdoors
               , let sources = [edgeSource e | e <- agRecovery ag, edgeTarget e == t, edgeColor e == c]
               , let without = accessFrom (removeEdges [e | e <- edges g, edgeTarget e == t] g) held
               , all (`elem` without) sources ]
           }

-- | A base as a set of sets: every set sorted, without duplicates (which the
-- algorithms can return), smaller sets first.
normaliseBase :: [[Vertex String]] -> [[Vertex String]]
normaliseBase = sortOn (\s -> (length s, s)) . nub . map (nub . sort)

hasCycle :: Graph String String -> Bool
hasCycle g = any (onCycle g) (edges g)

-- | Does the edge lie on a cycle, that is, does its target lead back to its
-- source?
onCycle :: Graph String String -> Edge String String -> Bool
onCycle g e = edgeSource e `elem` reach [] [edgeTarget e]
  where
    successors x = [edgeTarget e' | e' <- edges g, edgeSource e' == x]
    reach seen [] = seen
    reach seen (y : ys)
      | y `elem` seen = reach seen ys
      | otherwise = reach (y : seen) (successors y ++ ys)
