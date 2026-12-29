-- | A minimal, dependency-free test harness (only @base@), so the suite runs
-- with a bare GHC installation as well as with @cabal test@.
module Harness
  ( Test
  , Check
  , group
  , test
  , knownFailure
  , assertEqual
  , assertBool
  , assertSetOfSets
  , forAll
  , runTests
  ) where

import Control.Exception (SomeException, evaluate, try)
import Control.Monad (foldM, unless)
import Data.List (nub, sort)
import System.Exit (exitFailure)

-- | A check is the list of failure messages it produced; empty means passed.
type Check = [String]

data Test
  = Group String [Test]
  | Case String (Maybe String) Check
    -- ^ name, @Just reason@ if the case is a documented known failure, checks

group :: String -> [Test] -> Test
group = Group

test :: String -> [Check] -> Test
test name checks = Case name Nothing (concat checks)

-- | A test of behaviour that is known to be wrong in the library under test.
-- It passes while the checks fail; if the checks start passing the test is
-- reported as an unexpected pass, so the marker gets removed.
knownFailure :: String -> String -> [Check] -> Test
knownFailure name reason checks = Case name (Just reason) (concat checks)

assertEqual :: (Eq a, Show a) => String -> a -> a -> Check
assertEqual label expected actual
  | expected == actual = []
  | otherwise =
      [label ++ "\n      expected: " ++ show expected ++ "\n      actual:   " ++ show actual]

assertBool :: String -> Bool -> Check
assertBool label ok = if ok then [] else [label]

-- | Compare two lists of sets as sets of sets, ignoring the order inside each
-- set, the order of the sets and duplicate sets.
assertSetOfSets :: (Ord a, Show a) => String -> [[a]] -> [[a]] -> Check
assertSetOfSets label expected actual =
  assertEqual label (normalise expected) (normalise actual)
  where normalise = nub . sort . map (nub . sort)

-- | Run a check for every case; report only the first counterexample.
forAll :: Show a => [a] -> (a -> Check) -> Check
forAll cases prop = take 1
  [ "counterexample: " ++ show c ++ "\n      " ++ unwords msgs
  | c <- cases, let msgs = prop c, not (null msgs) ]

data Tally = Tally { passed :: !Int, failed :: !Int, xfailed :: !Int }

runTests :: Test -> IO ()
runTests t = do
  Tally p f x <- go "" (Tally 0 0 0) t
  putStrLn ""
  putStrLn $ show p ++ " passed, " ++ show f ++ " failed, "
          ++ show x ++ " known failures"
  unless (f == 0) exitFailure
  where
    go indent tally (Group name ts) = do
      putStrLn (indent ++ name)
      foldM (go (indent ++ "  ")) tally ts
    go indent tally (Case name known checks) = do
      result <- try (evaluate (forceMessages checks))
      let msgs = case result of
            Left e -> ["exception: " ++ show (e :: SomeException)]
            Right ms -> ms
      case (known, msgs) of
        (Nothing, []) -> do
          putStrLn (indent ++ "ok    " ++ name)
          pure tally { passed = passed tally + 1 }
        (Nothing, _) -> do
          putStrLn (indent ++ "FAIL  " ++ name)
          mapM_ (putStrLn . ((indent ++ "      ") ++)) msgs
          pure tally { failed = failed tally + 1 }
        (Just reason, []) -> do
          putStrLn (indent ++ "XPASS " ++ name)
          putStrLn (indent ++ "      marked as known failure (" ++ reason
                    ++ ") but now passes: turn it into a regular test")
          pure tally { failed = failed tally + 1 }
        (Just reason, _) -> do
          putStrLn (indent ++ "xfail " ++ name ++ "  [known issue: " ++ reason ++ "]")
          pure tally { xfailed = xfailed tally + 1 }

    forceMessages ms = if sum (map length ms) >= 0 then ms else ms
