-- | The analysis behind the web page, as a WebAssembly (WASI) command.
--
-- Standard input: the graph's name on the first line, then the graph file
-- (JSON, see "AccountGraphFile").
-- Standard output: one JSON object, see 'failure' and 'success'. Parse errors
-- are part of the output, so the exit code is 0 for them too.
module Main (main) where

import AccountAccessGraphs
import qualified AccountAccessGraphs as Graph
import AccountGraphAnalysis
import AccountGraphDot
import AccountGraphFile
import Json

import Data.Char (isDigit)
import Data.List (nub, stripPrefix)
import System.IO

main :: IO ()
main = do
  hSetEncoding stdin utf8
  hSetEncoding stdout utf8
  input <- getContents
  let (name, rest) = break (== '\n') input
      source = drop 1 rest
  putStr (encode (either (failure name) (success name) (parseAccountGraph name source)))

-- | @{"ok": false, "errors": [{"line": 3, "message": "..."}]}@; the line is
-- null if the message does not start with one.
failure :: String -> String -> JSON
failure name msgs = Object [("ok", Bool False), ("errors", Array (map err (lines msgs)))]
  where
    err msg = case stripPrefix (name ++ ":") msg of
      Just located | (n@(_ : _), ':' : ' ' : text) <- span isDigit located ->
        Object [("line", Number (read n)), ("message", String text)]
      _ -> Object [("line", Null), ("message", String msg)]

success :: String -> AccountGraph -> JSON
success name ag = Object
  [ ("ok", Bool True)
  , ("dot", String (renderAnalysedDot name ag))
  , ("plainDot", String (renderDot name ag))
  , ("accounts", Array (map account reports))
  , ("credentials", Array (map credential (analyseCredentials ag reports)))
  , ("attackers", Array (map attacker (analyseAttackers ag)))
  , ("vertices", vertices (Graph.vertices (agGraph ag)))
  , ("kinds", Array [Object [("name", vertex x), ("kind", String (kindName k))] | (x, k) <- agKinds ag])
  , ("init", vertices (initOrRoots ag))
  , ("initGiven", Bool (agInit ag /= Nothing))
    -- every line into a vertex: its sources, and whether it is recovery
  , ("definitions", Array
      [ Object [("target", vertex t), ("sources", vertices ss), ("recovery", Bool (any (`elem` agRecovery ag) es))]
      | (t, c) <- nub [(edgeTarget e, edgeColor e) | e <- Graph.edges (agGraph ag)]
      , let es = [e | e <- Graph.edges (agGraph ag), edgeTarget e == t, edgeColor e == c]
      , let ss = map edgeSource es ])
  ]
  where
    reports = analyseAccounts ag
    account r = Object
      [ ("name", vertex (arAccount r))
      , ("access", base (arAccess r))
      , ("viaRecovery", base (arViaRecovery r))
      , ("lockout", base (arLockout r))
      , ("recoveryRedundant", maybe Null Bool (arRecoveryRedundant r))
      , ("backdoorFor", Array (map String (arBackdoorFor r)))
      , ("enoughAlone", Array [ Object [("vertex", vertex u), ("addsNothing", vertices rest)]
                              | (u, rest) <- arEnoughAlone r ])
      , ("takeover", vertices (arTakeover r))
      , ("takeoverViaRecovery", vertices (arTakeoverViaRecovery r))
      ]
    credential c = Object
      [ ("name", vertex (crCredential c))
      , ("opens", Array (map vertex (crOpens c)))
      , ("locksOut", Array (map vertex (crLocksOut c)))
      ]
    attacker a = Object
      [ ("name", String (atName a))
      , ("from", maybe Null String (atFrom a))
      , ("holds", vertices (atHolds a))
      , ("getsInto", vertices (atGetsInto a))
      , ("backdoors", vertices (atBackdoors a))
      , ("recoveryUsed", Array [ Object [("target", vertex t), ("sources", vertices ss)]
                               | (t, ss) <- atRecoveryUsed a ])
      ]
    vertices = Array . map vertex
    base = Array . map (Array . map vertex)
    vertex (V n) = String n
