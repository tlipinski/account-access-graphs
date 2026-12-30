-- | Tests for the Graphviz output (AccountGraphDot).
module GraphDotTests (graphDotTests) where

import AccountAccessGraphs
import AccountGraphAnalysis
import AccountGraphDot
import AccountGraphFile
import Build
import Fixtures
import Harness

import Data.List (isInfixOf, isPrefixOf, nub, subsequences)

graphDotTests :: Test
graphDotTests = group "Graphviz output"
  [ analysedDotTests
  , test "small graph, line by line"
      [ withGraph [Init ["a"], "c" :<- ["a"], "c" :<~ ["b", "x"]] $ \ag ->
          assertEqual "dot"
            [ "digraph \"t\" {"
            , "  rankdir=LR;"
            , "  node [fontname=\"Helvetica\", fontsize=11];"
            , "  edge [fontname=\"Helvetica\", fontsize=9];"
            , ""
            , "  v1 [label=\"c\", " ++ plainStyle ++ "];"
            , "  v2 [label=\"a\", " ++ initStyle ++ "];"
            , "  v3 [label=\"b\", " ++ plainStyle ++ "];"
            , "  v4 [label=\"x\", " ++ plainStyle ++ "];"
            , ""
            , "  v2 -> v1 [color=\"#0072B2\"];"
            , "  j1 [shape=circle, label=\"&\", width=0.25, fixedsize=true, style=filled, "
                ++ "fillcolor=\"#D55E00\", color=\"#D55E00\", fontcolor=white, fontsize=9];"
            , "  v3 -> j1 [color=\"#D55E00\", arrowhead=none, style=dashed];"
            , "  v4 -> j1 [color=\"#D55E00\", arrowhead=none, style=dashed];"
            , "  j1 -> v1 [color=\"#D55E00\", style=dashed];"
            , "}" ]
            (lines (renderDot "t" ag))
      ]
  , test "vertex styles"
      [ withGraph ["b" :<- ["a"]] $ \ag ->
          assertBool "without init, vertices without incoming edges are shaded"
            (("v2 [label=\"a\", " ++ initStyle) `isInfixOf` renderDot "t" ag)
      , withGraph [Init ["b"], "b" :<- ["a"]] $ \ag ->
          let out = renderDot "t" ag
          in assertBool "init vertex shaded" (("v1 [label=\"b\", " ++ initStyle) `isInfixOf` out)
             ++ assertBool "others plain" (("v2 [label=\"a\", " ++ plainStyle) `isInfixOf` out)
      , withGraph [Vertices ["lonely"], "b" :<- ["a"]] $ \ag ->
          assertBool "vertices without edges are drawn" ("[label=\"lonely\"" `isInfixOf` renderDot "t" ag)
      ]
  , test "junctions"
      [ withGraph ["c" :<- ["a", "b"], "c" :<- ["d", "e"], "c" :<- ["f"], "i" :<- ["g", "h"]] $ \ag ->
          let out = renderDot "t" ag
          in assertEqual "one junction per multi-source colour, numbered in order"
               ["j1", "j2", "j3"] (junctionIds out)
      , assertBool "partly recovery (only in graphs built in code): edge into the target is solid"
          ("j1 -> v3 [color=\"#0072B2\"];" `isInfixOf` renderDot "t" (AccountGraph
             (G [V "a", V "b", V "c"] [E (V "a") (V "c") (C "r"), E (V "b") (V "c") (C "r")] [C "r"])
             Nothing [E (V "b") (V "c") (C "r")] [] []))
      ]
  , test "colours cycle through the palette"
      [ withGraph ["b" :<- ["a" ++ show i] | i <- [1 .. length dotPalette + 1]] $ \ag ->
          let out = renderDot "t" ag
              n = length dotPalette + 1
          in assertEqual "first definition" (head dotPalette) (colourOf "v2 -> v1" out)
             ++ assertEqual "second definition" (dotPalette !! 1) (colourOf "v3 -> v1" out)
             ++ assertEqual "colour after the last wraps around" (head dotPalette)
                  (colourOf ("v" ++ show (n + 1) ++ " -> v1") out)
      ]
  , test "names are quoted and escaped"
      [ assertBool "quotes and backslashes"
          ("label=\"say \\\"hi\\\" \\\\o/\"" `isInfixOf`
             renderDot "t" (AccountGraph (G [V "say \"hi\" \\o/"] [] []) Nothing [] [] []))
      , assertBool "title" ("digraph \"my \\\"graph\\\"\" {" `isPrefixOf` renderDot "my \"graph\"" (AccountGraph (G [] [] []) Nothing [] [] []))
      ]
  , test "graphs built in code: endpoints missing from the vertex list still get nodes"
      [ assertBool "node for b" ("[label=\"b\"" `isInfixOf`
          renderDot "t" (AccountGraph (G [V "a"] [E (V "a") (V "b") (C "r")] [C "r"]) Nothing [] [] []))
      ]
  , test "edge and node counts (all 3-vertex graphs)"
      [ forAll (map Shown allGraphs3) $ \(Shown g) ->
          let sg = stringGraph g
              out = renderDot "t" (AccountGraph sg Nothing [] [] [])
              groupSizes = [ length [e | e <- edges sg, edgeTarget e == t, edgeColor e == c]
                           | (t, c) <- nub [(edgeTarget e, edgeColor e) | e <- edges sg] ]
          in assertEqual "vertex nodes" 3 (length [l | l <- lines out, "  v" `isPrefixOf` l, "[label=" `isInfixOf` l])
             ++ assertEqual "junctions" (length (filter (> 1) groupSizes)) (length (junctionIds out))
             ++ assertEqual "arrows" (sum [if n > 1 then n + 1 else 1 | n <- groupSizes])
                  (length (filter (" -> " `isInfixOf`) (lines out)))
      ]
  ]
  where
    initStyle = "shape=box, style=\"rounded,filled\", fillcolor=\"#eef3fb\", color=\"#4a6fa5\""
    plainStyle = "shape=box, color=\"#333333\""

    junctionIds out = [takeWhile (/= ' ') (drop 2 l) | l <- lines out, "  j" `isPrefixOf` l, "shape=circle" `isInfixOf` l]

    -- the line colour of the given arrow, e.g. "v2 -> v1"
    colourOf arrow out = case [l | l <- lines out, ("  " ++ arrow ++ " [") `isPrefixOf` l] of
      (l : _) -> takeWhile (/= '"') (drop (length "color=\"") (snd (breakOn "color=\"" l)))
      [] -> "(no edge)"
    breakOn pat s = go "" s
      where go acc r | pat `isPrefixOf` r || null r = (reverse acc, r)
                     | otherwise = go (head r : acc) (tail r)

    stringGraph (G vs es cs) =
      G [V [x] | V x <- vs] [E (V [s]) (V [t]) (C [c]) | E (V s) (V t) (C c) <- es] [C [c] | C c <- cs]

------------------------------------------------------------------------------

-- | Tests for the analysis (AccountGraphAnalysis) and the annotated drawing.
analysedDotTests :: Test
analysedDotTests = group "analysis and annotated drawing"
  [ test "account reports (bank example)"
      [ withGraph bankSrc $ \ag ->
          let reports = analyseAccounts ag
              bank = [r | r <- reports, arAccount r == V "bank"]
              mail = [r | r <- reports, arAccount r == V "mail"]
          in assertEqual "accounts" [V "mail", V "bank"] (map arAccount reports)
             ++ assertEqual "bank access, smaller sets first"
                  [[[V "passport"], [V "pwd_mail"], [V "phone", V "pwd_bank"]]] (map arAccess bank)
             ++ assertEqual "bank via recovery" [[[V "passport"], [V "pwd_mail"]]] (map arViaRecovery bank)
             ++ assertEqual "bank recovery not redundant" [Just False] (map arRecoveryRedundant bank)
             ++ assertEqual "mail has no recovery" [Nothing] (map arRecoveryRedundant mail)
             ++ assertEqual "mail needs no recovery" [[]] (map arViaRecovery mail)
      ]
  , test "enough alone"
      [ withGraph [Init ["pwd", "card"], "bank" :<- ["pwd"], "card" :<- ["bank"], "transfer" :<- ["bank", "card"]] $ \ag ->
          assertEqual "the card is copied from the bank: it adds nothing to transfers"
            [(V "transfer", [(V "bank", [V "card"])])] (enough ag)
      , withGraph [Init ["pwd", "card"], "bank" :<- ["pwd"], "transfer" :<- ["bank", "card"]] $ \ag ->
          assertEqual "a card of its own protects transfers" [] (enough ag)
      , withGraph [Init ["pwd"], Init ["pwd_mail"], "mail" :<- ["pwd_mail"], "bank" :<- ["pwd", "mail"], "bank" :<~ ["mail"]] $ \ag ->
          assertEqual "recovery counts: mail alone opens the bank"
            [(V "bank", [(V "mail", [V "pwd"])])] (enough ag)
      , withGraph [Init ["x"], "b" :<- ["a", "x"], "c" :<- ["y"]] $ \ag ->
          assertEqual "nothing to say without access" [] (enough ag)
      , withGraph [Init ["y"], "a" :<- ["b", "x"], "x" :<- ["b"], "b" :<- ["y"], "b" :<~ ["a"]] $ \ag ->
          assertEqual "on a cycle; x comes only from b, so it is enough too"
            [(V "a", [(V "b", [V "x"]), (V "x", [V "b"])])] (enough ag)
      , withGraph [Init ["a"], "b" :<- ["a"]] $ \ag ->
          assertEqual "a single source asks for nothing more" [] (enough ag)
      , forAll [(Shown g, v) | g <- allGraphs3, v <- vertices g] $ \(Shown g, v) ->
          let roots = [x | x <- vertices g, not (hasIncomingEdge g x)]
              sets = subsequences roots
              opens x held = x `elem` accessFrom g held
              definitions = nub [[edgeSource e | e <- edges g, edgeTarget e == v, edgeColor e == c]
                                | c <- [edgeColor e | e <- edges g, edgeTarget e == v]]
              needed = [u | u <- vertices g, not (null definitions), all (u `elem`) definitions]
              expected = [ u | u <- needed, any (any (/= u)) definitions, any (opens v) sets
                             , all (\held -> opens u held == opens v held) sets ]
          in assertEqual "reported exactly when whoever gets u from V_init gets v"
               expected (map fst (enoughAlone g roots v))
      ]
  , test "taking over an account"
      [ withGraph bankSrc $ \ag ->
          assertEqual "the mail recovers the bank, the bank opens nothing"
            [(V "mail", [V "bank"], [V "bank"]), (V "bank", [], [])] (takeovers ag)
      , withGraph
          [ Init ["m", "sim"], "vault" :<- ["m"], "pwd" :<- ["vault"], "shop" :<- ["pwd"], "bank" :<- ["pwd", "sim"]
          , "blog" :<~ ["shop"], Kinds Password ["pwd"] ] $ \ag ->
          assertEqual "through a kept password and further accounts, but not without the SIM"
            [(V "vault", [V "shop", V "blog"], [V "blog"]), (V "shop", [V "blog"], [V "blog"]), (V "bank", [], []), (V "blog", [], [])]
            (takeovers ag)
      , withGraph [Init ["s"], "a" :<- ["b"], "b" :<- ["a"], "c" :<- ["a", "s"]] $ \ag ->
          assertEqual "on a cycle, and without access from V_init"
            [(V "a", [V "b"], []), (V "b", [V "a"], []), (V "c", [], [])] (takeovers ag)
      ]
  , test "credential reports (bank example)"
      [ withGraph bankSrc $ \ag ->
          let creds = analyseCredentials ag (analyseAccounts ag)
              of_ c = [(crOpens r, crLocksOut r) | r <- creds, crCredential r == V c]
          in assertEqual "pwd_mail" [([V "mail", V "bank"], [V "mail"])] (of_ "pwd_mail")
             ++ assertEqual "phone" [([], [])] (of_ "phone")
             ++ assertEqual "passport" [([V "bank"], [])] (of_ "passport")
      , withGraph [Init ["a"], "c" :<- ["a", "b"]] $ \ag ->
          assertEqual "accounts without access are not locked out"
            [[]] [crLocksOut r | r <- analyseCredentials ag (analyseAccounts ag)]
      ]
  , test "attackers (bank example)"
      [ withGraph (bankSrc ++ [Attacker "phisher" ["pwd_mail", "pwd_bank"], Attacker "courier" ["passport"], Attacker "nobody" ["phone"]]) $ \ag ->
          let attackers = analyseAttackers ag
              out = renderAnalysedDot "t" ag
          in assertEqual "phisher: mail by login, bank only through mail recovery"
               [AttackerReport "phisher" [V "pwd_mail", V "pwd_bank"] [V "mail", V "bank"] [V "bank"] [(V "bank", [V "mail"])] Nothing]
               (take 1 attackers)
             ++ assertEqual "courier: bank through passport recovery"
                  [([V "bank"], [V "bank"], [(V "bank", [V "passport"])])]
                  [(atGetsInto r, atBackdoors r, atRecoveryUsed r) | r <- attackers, atName r == "courier"]
             ++ assertEqual "nobody: nothing" [([], [])] [(atGetsInto r, atBackdoors r) | r <- attackers, atName r == "nobody"]
             ++ assertEqual "account reports name the attackers"
                  [(V "mail", []), (V "bank", ["phisher", "courier"])]
                  [(arAccount r, arBackdoorFor r) | r <- analyseAccounts ag]
             ++ assertBool "drawing" ("backdoor for: phisher, courier" `isInfixOf` out)
      , withGraph [Init ["a"], "b" :<- ["a", "x"], "b" :<~ ["c"], Attacker "t" ["b"]] $ \ag ->
          assertEqual "an account the attacker holds is not listed"
            [([], [])] [(atGetsInto r, atBackdoors r) | r <- analyseAttackers ag]
      , withGraph ["a" :<- ["s", "x"], "b" :<- ["a"], "a" :<~ ["b"], "b" :<~ ["s"], Attacker "t" ["s"]] $ \ag ->
          assertEqual "through a cycle: a only by b's recovery, then b"
            [([V "a", V "b"], [V "a", V "b"], [(V "a", [V "b"]), (V "b", [V "s"])])]
            [(atGetsInto r, atBackdoors r, atRecoveryUsed r) | r <- analyseAttackers ag]
      , withGraph ["x" :<- ["p", "q"], "x" :<~ ["y"], "y" :<~ ["x"], "y" :<~ ["s"], Attacker "t" ["s"]] $ \ag ->
          assertEqual "y <~ x is not a way in: t gets into x only through y"
            [[(V "x", [V "y"]), (V "y", [V "s"])]] (map atRecoveryUsed (analyseAttackers ag))
      ]
  , test "kinds: accounts and the attackers they bring"
      [ withGraph
          [ Init ["master", "pwd_mail", "phone", "sim", "q"]
          , "vault" :<- ["master", "totp"], "totp" :<- ["phone"], "pwd_bank" :<- ["vault"]
          , "mail" :<- ["pwd_mail"], "mail" :<~ ["q"], "bank" :<- ["pwd_bank", "sim"], "bank" :<~ ["mail"]
          , Kinds Password ["master", "pwd_mail", "pwd_bank"], Kinds Credential ["totp"], Kinds Sms ["sim"]
          , Kinds Device ["phone"], Kinds WeakSecret ["q"]
          , Attacker "guesser" ["master"] ] $ \ag ->
          let attackers = [(atName r, atHolds r, atFrom r, atGetsInto r, atBackdoors r) | r <- analyseAttackers ag]
          in assertEqual "accounts: vertices with a kind are not accounts"
               [V "vault", V "mail", V "bank"] (accounts ag)
             ++ assertEqual "attacker lines first, then kinds; a line replaces the kind's attacker of the same name"
                  [ ("guesser", [V "master"], Nothing, [], [])
                  , ("phisher", [V "master", V "pwd_bank", V "pwd_mail"], Just "gets every password", [V "mail", V "bank"], [V "bank"])
                  , ("simswap", [V "sim"], Just "gets every sms", [], [])
                  , ("remote", [V "master", V "pwd_bank", V "pwd_mail", V "sim", V "q"], Just "gets every password, sms and secret", [V "mail", V "bank"], [])
                  , ("thief-phone", [V "phone"], Just "steals the device", [], []) ]
                  attackers
             ++ assertEqual "credential reports only name accounts"
                  [[V "mail", V "bank"]] [crOpens c | c <- analyseCredentials ag (analyseAccounts ag), crCredential c == V "pwd_mail"]
      , withGraph [Init ["q"], "mail" :<~ ["q"], Kinds WeakSecret ["q"]] $ \ag ->
          assertEqual "the guesser of the kind finds the backdoor"
            [("guesser", [V "mail"])] [(atName r, atBackdoors r) | r <- analyseAttackers ag]
            ++ assertEqual "and the account names it" [["guesser"]] (map arBackdoorFor (analyseAccounts ag))
      , withGraph
          [ Init ["pwd", "key", "sim"], "mail" :<- ["pwd", "key"], "mail" :<~ ["pwd", "sim"]
          , Kinds Password ["pwd"], Kinds Device ["key"], Kinds Sms ["sim"] ] $ \ag ->
          assertEqual "only the remote attacker finds a recovery that takes a password and an SMS"
            [("phisher", []), ("simswap", []), ("remote", [V "mail"]), ("thief-key", [])]
            [(atName r, atBackdoors r) | r <- analyseAttackers ag]
      , withGraph [Init ["p", "q"], "a" :<- ["p", "q"], Kinds Password ["p", "q"]] $ \ag ->
          assertEqual "no remote attacker who would only repeat the phisher" ["phisher"] (map atName (analyseAttackers ag))
      , withGraph ["b" :<- ["a"]] $ \ag -> assertEqual "no kinds, no attackers" [] (analyseAttackers ag)
      ]
  , test "annotations in the boxes"
      [ withGraph bankSrc $ \ag ->
          let out = renderAnalysedDot "bank" ag
          in assertBool "bank access" ("access: {phone, pwd_bank}" `isInfixOf` out)
             ++ assertBool "bank via recovery" ("via recovery: {passport} {pwd_mail}" `isInfixOf` out)
             ++ assertBool "bank lockout" ("lockout: {passport, phone, pwd_mail} {passport, pwd_bank, pwd_mail}" `isInfixOf` out
                                          || "lockout: {passport, phone, pwd_mail}" `isInfixOf` out)
             ++ assertBool "credential opens" ("opens alone: mail, bank" `isInfixOf` out)
             ++ assertBool "credential locks out" ("loss locks out: mail" `isInfixOf` out)
             ++ assertBool "title" ("label=<<b>bank</b>>;" `isInfixOf` out)
             ++ assertBool "no cycle note" (not ("cycle" `isInfixOf` out))
      , withGraph [Init ["x"], "c" :<- ["a", "b"], "b" :<- ["x"], "b" :<~ ["y"]] $ \ag ->
          let out = renderAnalysedDot "t" ag
          in assertBool "no access" ("no access from V_init" `isInfixOf` out)
             ++ assertBool "no lockout line without access" (not ("lockout: none" `isInfixOf` out && countOf "lockout:" out > 1))
             ++ assertEqual "only b has a lockout line" 1 (countOf "lockout:" out)
      , withGraph [Init ["a"], "b" :<~ ["a"]] $ \ag ->
          assertBool "access only via recovery" ("access: only via recovery" `isInfixOf` renderAnalysedDot "t" ag)
      , withGraph ["a" :<- ["b"], "b" :<~ ["a"], "b" :<- ["c"]] $ \ag ->
          assertBool "a note on thick lines, no warning (lockout bases are correct on cycles)"
            ("thick lines: on a cycle" `isInfixOf` renderAnalysedDot "t" ag
             && not ("cycles" `isInfixOf` renderAnalysedDot "t" ag))
      , withGraph ["x&y" :<- ["a<b"]] $ \ag ->
          let out = renderAnalysedDot "t" ag
          in assertBool "names escaped in HTML labels" ("<b>x&amp;y</b>" `isInfixOf` out && "{a&lt;b}" `isInfixOf` out)
      , withGraph ["t" :<- ["pwd" ++ show i ++ "longname"] | i <- [1 .. 6 :: Int]] $ \ag ->
          let out = renderAnalysedDot "t" ag
          in assertBool "long lines are wrapped between sets"
               ("access: {pwd1longname} {pwd2longname}<br align=\"left\"/>&#160;&#160;&#160;&#160;{pwd3longname}" `isInfixOf` out)
             ++ assertBool "and inside a set after a comma" ("pwd2longname,<br align=\"left\"/>" `isInfixOf` out)
      ]
  , test "edges on a cycle are thick"
      [ withGraph ["a" :<- ["b"], "b" :<~ ["a"], "b" :<- ["c"]] $ \ag ->
          let out = renderDot "t" ag
          in assertEqual "b -> a, a -> b (dashed) thick; c -> b not"
               [ "  v2 -> v1 [color=\"#0072B2\", penwidth=2.5];"
               , "  v1 -> v2 [color=\"#0072B2\", style=dashed, penwidth=2.5];"
               , "  v3 -> v2 [color=\"#D55E00\"];" ]
               (filter (" -> " `isInfixOf`) (lines out))
      , withGraph [Init ["x"], "b" :<- ["a", "x"], "a" :<- ["b"]] $ \ag ->
          assertEqual "into a junction only from the source on the cycle, out of it thick"
            [ "  v2 -> j1 [color=\"#0072B2\", arrowhead=none, penwidth=2.5];"
            , "  v3 -> j1 [color=\"#0072B2\", arrowhead=none];"
            , "  j1 -> v1 [color=\"#0072B2\", penwidth=2.5];"
            , "  v1 -> v2 [color=\"#0072B2\", penwidth=2.5];" ]
            (filter (" -> " `isInfixOf`) (lines (renderDot "t" ag)))
      , forAll (map Shown allGraphs3) $ \(Shown g) ->
          let out = renderDot "t" (AccountGraph (stringGraph g) Nothing [] [] [])
          in assertEqual "thick lines exactly in cyclic graphs" (not (isAcyclic g)) ("penwidth" `isInfixOf` out)
      ]
  , test "plain and annotated drawings have the same nodes and arrows (all 3-vertex graphs)"
      [ forAll (map Shown allGraphs3) $ \(Shown g) ->
          let ag = AccountGraph (stringGraph g) Nothing [] [] []
              arrows = filter (" -> " `isInfixOf`) . lines
          in assertEqual "arrows" (arrows (renderDot "t" ag)) (arrows (renderAnalysedDot "t" ag))
      ]
  ]
  where
    takeovers ag = [(arAccount r, arTakeover r, arTakeoverViaRecovery r) | r <- analyseAccounts ag]
    enough ag = [(arAccount r, arEnoughAlone r) | r <- analyseAccounts ag, not (null (arEnoughAlone r))]
    bankSrc = [ Init ["pwd_mail", "pwd_bank", "phone", "passport"], "mail" :<- ["pwd_mail"]
              , "bank" :<- ["pwd_bank", "phone"], "bank" :<~ ["mail"], "bank" :<~ ["passport"] ]
    countOf pat s = length [() | t <- tails' s, pat `isPrefixOf` t]
    tails' [] = [[]]
    tails' s@(_ : r) = s : tails' r
    stringGraph (G vs es cs) =
      G [V [x] | V x <- vs] [E (V [s]) (V [t]) (C [c]) | E (V s) (V t) (C c) <- es] [C [c] | C c <- cs]
