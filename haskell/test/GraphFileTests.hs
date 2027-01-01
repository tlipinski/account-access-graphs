-- | Tests for graph files (AccountGraphFile) and the JSON underneath (Json).
module GraphFileTests (graphFileTests) where

import AccountAccessGraphs
import AccountGraphAnalysis
import AccountGraphFile
import Fixtures
import Harness
import Json

import Data.List (intercalate, isInfixOf, nub, sort)

-- | Takes the contents of examples/bank.json.
graphFileTests :: String -> Test
graphFileTests bankFile = group "graph files"
  [ exampleTests bankFile
  , jsonTests
  , graphTests
  , errorTests
  , renderTests
  ]

parse :: String -> Either String AccountGraph
parse = parseAccountGraph "test.json"

-- | Run checks on a successfully parsed graph; a parse error fails the test.
parsed :: String -> (AccountGraph -> Check) -> Check
parsed src k = either (\e -> ["unexpected parse error:\n      " ++ e]) k (parse src)

-- | A file with these things (JSON objects, as text).
file :: [String] -> String
file things = "{\"format\": 1, \"things\": [" ++ intercalate ", " things ++ "]}"

edgeS :: String -> String -> String -> Edge String String
edgeS s t c = E (V s) (V t) (C c)

------------------------------------------------------------------------------

exampleTests :: String -> Test
exampleTests bankFile = test "examples/bank.json is the bank example from Fixtures"
  [ either (\e -> ["parse error:\n      " ++ e]) check (parseAccountGraph "examples/bank.json" bankFile) ]
  where
    check ag =
      let g = agGraph ag
      in assertEqual "vertices" (sort (vertices bankGraph)) (sort (vertices g))
         ++ assertEqual "edges" (sort (map key (map named bankEdges))) (sort (map key (edges g)))
         ++ assertEqual "colours" [C "1", C "2", C "3"] (colors g)
         ++ assertEqual "init" (Just (sort bankCredentials)) (fmap sort (agInit ag))
         ++ assertEqual "recovery edges" (sort (map key (map named bankRecoveryEdges))) (sort (map key (agRecovery ag)))
         ++ assertSetOfSets "access base of bank"
              (accessBase bankGraph (v "bank") bankCredentials)
              (accessBase g (v "bank") (initOrRoots ag))
    key (E (V s) (V t) (C c)) = (s, t, c)
    -- the fixture's colours happen to be the numbers of the ways in the file
    named (E s t (C c)) = E s t (C (colourName c))
    colourName c = case c of
      'a' -> "1"
      'r' -> "2"
      _ -> "3"

jsonTests :: Test
jsonTests = group "JSON"
  [ test "values"
      [ assertEqual "a little of everything"
          (Right (Object [ ("a", Array [Number 1, Number (-2.5), Number 1000, Number 0.01])
                         , ("b", Object []), ("c", Array []), ("d", Bool True), ("e", Bool False), ("f", Null) ]))
          (parseJson " {\"a\": [1, -2.5, 1e3, 1E-2],\n\"b\": {}, \"c\":[] , \"d\": true, \"e\": false, \"f\": null}\n")
      , assertEqual "escapes" (Right (String "q\"b\\s/n\nt\té😀"))
          (parseJson "\"q\\\"b\\\\s\\/n\\nt\\t\\u00e9\\ud83d\\ude00\"")
      , assertEqual "text as it is" (Right (String "żółć 📱")) (parseJson "\"żółć 📱\"")
      ]
  , test "errors come with their line"
      [ bad "{\"a\": 1,}" 1 "expected a key"
      , bad "{\n\"a\" 1}" 2 "expected ':'"
      , bad "[1,\n2,\n]" 3 "where a value should be"
      , bad "[1 2]" 1 "expected ',' or ']'"
      , bad "\"open" 1 "without its closing quote"
      , bad "\"a\nb\"" 1 "a line break"
      , bad "{\"a\": 1, \"a\": 2}" 1 "the key \"a\" comes twice"
      , bad "{} x" 1 "after the end"
      , bad "" 1 "the text ends"
      , bad "01" 1 "a number"
      , bad "\"\\x\"" 1 "unknown escape"
      ]
  , test "written and read back"
      [ let v = Object [ ("name", String "a \"b\"\n\\ é"), ("list", Array [Number 1, Number 2.5, Null])
                       , ("nested", Array [Object [("x", Array [String "y"])]]) ]
        in assertEqual "encode" (Right v) (parseJson (encode v))
           ++ assertEqual "pretty" (Right v) (parseJson (pretty v))
      , assertEqual "short lists and objects on one line"
          "{\n  \"a\": [\n    {\"x\": [1, 2]}\n  ],\n  \"b\": {\"c\": true}\n}\n"
          (pretty (Object [("a", Array [Object [("x", Array [Number 1, Number 2])]]), ("b", Object [("c", Bool True)])]))
      ]
  ]
  where
    bad text line fragment = case parseJson text of
      Left (n, msg) -> assertEqual ("line of the error in " ++ show text) line n
                       ++ assertBool (show msg ++ " contains " ++ show fragment) (fragment `isInfixOf` msg)
      Right v -> ["expected an error for " ++ show text ++ ", got " ++ show v]

graphTests :: Test
graphTests = group "graphs"
  [ test "things, ways and colours"
      [ parsed (file [ "{\"name\": \"c\", \"ways\": [{\"with\": [\"a\", \"b\"]}, {\"with\": [\"d\"], \"recovery\": true}]}"
                     , "{\"name\": \"a\", \"held\": true}", "{\"name\": \"b\"}", "{\"name\": \"d\"}"
                     , "{\"name\": \"e\", \"ways\": [{\"with\": [\"a\"]}]}" ]) $ \ag ->
          assertEqual "vertices in the order of the file" [V "c", V "a", V "b", V "d", V "e"] (vertices (agGraph ag))
          ++ assertEqual "edges: the n-th way into a thing has colour n"
               [edgeS "a" "c" "1", edgeS "b" "c" "1", edgeS "d" "c" "2", edgeS "a" "e" "1"] (edges (agGraph ag))
          ++ assertEqual "colours" [C "1", C "2"] (colors (agGraph ag))
          ++ assertEqual "recovery" [edgeS "d" "c" "2"] (agRecovery ag)
          ++ assertEqual "held" (Just [V "a"]) (agInit ag)
      ]
  , test "a way that is off is not in the graph, and numbers no colour"
      [ parsed (file [ "{\"name\": \"c\", \"ways\": [{\"with\": [\"a\"], \"off\": true}, {\"with\": [\"b\"]}, {\"with\": [\"a\"], \"note\": \"again\"}]}"
                     , "{\"name\": \"a\"}", "{\"name\": \"b\"}" ]) $ \ag ->
          assertEqual "edges" [edgeS "b" "c" "1", edgeS "a" "c" "2"] (edges (agGraph ag))
      , parsed (file [ "{\"name\": \"c\", \"ways\": [{\"with\": [\"a\"], \"off\": true}]}", "{\"name\": \"a\"}" ]) $ \ag ->
          assertEqual "c is a vertex without edges" ([V "c", V "a"], []) (vertices (agGraph ag), edges (agGraph ag))
      ]
  , test "kinds and attackers"
      [ parsed ("{\"format\": 1, \"things\": ["
                ++ "{\"name\": \"m\", \"kind\": \"account\", \"ways\": [{\"with\": [\"p\", \"s\", \"k\", \"q\", \"c\"]}]},"
                ++ "{\"name\": \"p\", \"kind\": \"password\"}, {\"name\": \"s\", \"kind\": \"sms\"}, {\"name\": \"k\", \"kind\": \"device\"},"
                ++ "{\"name\": \"q\", \"kind\": \"secret\"}, {\"name\": \"c\", \"kind\": \"credential\"}, {\"name\": \"lonely\", \"kind\": \"account\"}],"
                ++ "\"attackers\": [{\"name\": \"thief\", \"description\": \"x\", \"holds\": [\"k\", \"s\"]}]}") $ \ag ->
          assertEqual "kinds; account is none"
            [(V "p", Password), (V "s", Sms), (V "k", Device), (V "q", WeakSecret), (V "c", Credential)] (agKinds ag)
          ++ assertEqual "attackers" [("thief", [V "k", V "s"])] (agAttackers ag)
          ++ assertEqual "nothing held" (Just []) (agInit ag)
      ]
  , test "descriptions and notes are for people"
      [ parsed ("{\"format\": 1, \"description\": \"d\", \"things\": [{\"name\": \"b\", \"description\": \"x\","
                ++ " \"ways\": [{\"with\": [\"a\"], \"note\": \"n\"}]}, {\"name\": \"a\", \"held\": false}]}") $ \ag ->
          assertEqual "edges" [edgeS "a" "b" "1"] (edges (agGraph ag))
      ]
  , test "names are any text"
      [ parsed (file ["{\"name\": \"b[1] <- x\", \"ways\": [{\"with\": [\"a + b, c # d\"]}]}", "{\"name\": \"a + b, c # d\"}"]) $ \ag ->
          assertEqual "edges" [edgeS "a + b, c # d" "b[1] <- x" "1"] (edges (agGraph ag))
      ]
  , test "an empty graph"
      [ parsed (file []) $ \ag -> assertEqual "nothing" ([], []) (vertices (agGraph ag), edges (agGraph ag)) ]
  ]

errorTests :: Test
errorTests = group "errors"
  [ test "what is not JSON: the line"
      [ case parse "{\"format\": 1,\n  \"things\": [}" of
          Left e -> assertBool e ("test.json:2: " `isInfixOf` e)
          Right _ -> ["expected an error"]
      ]
  , test "what is wrong in the graph: where"
      [ err "[]" "the file: expected an object"
      , err "{\"things\": []}" "no \"format\""
      , err "{\"format\": 2, \"things\": []}" "format 2"
      , err "{\"format\": 1}" "no \"things\""
      , err "{\"format\": 1, \"things\": [], \"colours\": []}" "the file: unknown field \"colours\""
      , err (file ["{\"name\": \"a\", \"colour\": 1}"]) "things[0]: unknown field \"colour\""
      , err (file ["{\"kind\": \"device\"}"]) "things[0]: no \"name\""
      , err (file ["{\"name\": 1}"]) "things[0]: the name: expected text"
      , err (file ["{\"name\": \"a\", \"kind\": \"phone\"}"]) "things[0] (a): unknown kind \"phone\" (expected account, credential, password, sms, secret, device)"
      , err (file ["{\"name\": \"a\", \"held\": \"yes\"}"]) "things[0] (a): held: expected true or false"
      , err (file ["{\"name\": \"a\", \"ways\": {}}"]) "things[0] (a): ways: expected a list"
      , err (file ["{\"name\": \"a\", \"ways\": [{\"with\": \"b\"}]}"]) "things[0] (a): ways[0]: with: expected a list"
      , err (file ["{\"name\": \"a\", \"ways\": [{\"recovery\": true}]}"]) "things[0] (a): ways[0]: no \"with\""
      , err (file ["{\"name\": \"a\"}", "{\"name\": \"a\"}"]) "the thing \"a\" comes twice"
      , err (file ["{\"name\": \"\"}"]) "a name is text without control characters"
      , err (file ["{\"name\": \"a\", \"ways\": [{\"with\": [\"b\"]}]}"]) "a: a way with \"b\", which is not a thing"
      , err (file ["{\"name\": \"a\", \"ways\": [{\"with\": []}]}"]) "a: a way with nothing"
      , err (file ["{\"name\": \"a\", \"ways\": [{\"with\": [\"b\", \"b\"]}]}", "{\"name\": \"b\"}"]) "a: a way with \"b\" twice"
      , err (file ["{\"name\": \"a\", \"ways\": [{\"with\": [\"b\", \"c\"]}, {\"with\": [\"c\", \"b\"], \"recovery\": true}]}", "{\"name\": \"b\"}", "{\"name\": \"c\"}"])
            "a: two ways in with c + b (switch one off)"
      , err "{\"format\": 1, \"things\": [{\"name\": \"a\"}], \"attackers\": [{\"name\": \"x\", \"holds\": [\"b\"]}]}" "the attacker \"x\" holds \"b\", which is not a thing"
      , err "{\"format\": 1, \"things\": [{\"name\": \"a\"}], \"attackers\": [{\"name\": \"x\", \"holds\": [\"a\"]}, {\"name\": \"x\", \"holds\": [\"a\"]}]}" "the attacker \"x\" comes twice"
      ]
  , test "an attacker may hold nothing"
      [ case parse "{\"format\": 1, \"things\": [{\"name\": \"a\", \"kind\": \"account\"}], \"attackers\": [{\"name\": \"x\", \"holds\": []}]}" of
          Left e -> [e]
          Right ag -> assertEqual "attackers" [("x", [])] (agAttackers ag)
                   ++ assertEqual "gets into" [("x", [])] [(atName r, atGetsInto r) | r <- analyseAttackers ag]
      ]
  , test "every error is reported, one per line"
      [ case parse (file ["{\"name\": \"a\", \"kind\": \"phone\"}", "{\"name\": \"b\", \"held\": 1}"]) of
          Left e -> assertEqual "two errors" 2 (length (lines e)) ++ assertBool "with the file" (all ("test.json: " `isInfixOf`) (lines e))
          Right _ -> ["expected errors"]
      ]
  , test "a way that is off may repeat another"
      [ parsed (file ["{\"name\": \"a\", \"ways\": [{\"with\": [\"b\"]}, {\"with\": [\"b\"], \"recovery\": true, \"off\": true}]}", "{\"name\": \"b\"}"]) $ \ag ->
          assertEqual "edges" [edgeS "b" "a" "1"] (edges (agGraph ag)) ]
  , test "overlapping ways are not the same"
      [ parsed (file ["{\"name\": \"c\", \"ways\": [{\"with\": [\"a\"]}, {\"with\": [\"a\", \"b\"]}]}", "{\"name\": \"a\"}", "{\"name\": \"b\"}"]) $ \ag ->
          assertEqual "edges" 3 (length (edges (agGraph ag))) ]
  ]
  where
    err src fragment = case parse src of
      Left e -> assertBool ("message for " ++ show src ++ " contains " ++ show fragment ++ ": " ++ e)
                  (("test.json: " ++ fragment) `isInfixOf` e || (fragment `isInfixOf` e && "test.json: " `isInfixOf` e))
      Right _ -> ["expected an error for " ++ show src]

renderTests :: Test
renderTests = group "renderAccountGraph"
  [ test "output"
      [ assertEqual "things in vertex order, ways grouped by target and colour, recovery"
          (unlines
            [ "{"
            , "  \"format\": 1,"
            , "  \"things\": ["
            , "    {\"name\": \"x\", \"kind\": \"device\"},"
            , "    {\"name\": \"a\", \"kind\": \"password\", \"held\": true},"
            , "    {"
            , "      \"name\": \"b\","
            , "      \"kind\": \"account\","
            , "      \"ways\": ["
            , "        {\"with\": [\"a\", \"y\"]},"
            , "        {\"with\": [\"x\"], \"recovery\": true}"
            , "      ]"
            , "    },"
            , "    {\"name\": \"y\", \"kind\": \"password\"}"
            , "  ],"
            , "  \"attackers\": ["
            , "    {\"name\": \"thief\", \"holds\": [\"a\", \"y\"]}"
            , "  ]"
            , "}" ])
          (renderAccountGraph AccountGraph
            { agGraph = G [V "x", V "a", V "b", V "y"] [edgeS "a" "b" "r", edgeS "x" "b" "g", edgeS "y" "b" "r"] [C "r", C "g"]
            , agInit = Just [V "a"]
            , agRecovery = [edgeS "x" "b" "g"]
            , agAttackers = [("thief", [V "a", V "y"])]
            , agKinds = [(V "x", Device), (V "a", Password), (V "y", Password)] })
      , assertBool "a way only partly of recovery edges is not recovery; without init the roots are held"
          (all (`isInfixOf` renderAccountGraph (AccountGraph (G [V "a", V "b", V "c"] [edgeS "a" "c" "r", edgeS "b" "c" "r"] [C "r"])
                                                              Nothing [edgeS "a" "c" "r"] [] []))
               ["{\"name\": \"a\", \"held\": true}", "{\"with\": [\"a\", \"b\"]}"])
      ]
  , test "render then parse gives back the graph (all 3-vertex graphs without duplicate ways)"
      [ forAll (map Shown (filter noDuplicates allGraphs3)) $ \(Shown g) ->
          let ag = AccountGraph
                { agGraph = stringGraph g
                , agInit = Just (take 2 (vertices (stringGraph g)))
                , agRecovery = [e | e <- edges (stringGraph g), edgeColor e == C "g"]
                , agAttackers = [("x", take 1 (vertices (stringGraph g))), ("y", drop 1 (vertices (stringGraph g)))]
                , agKinds = zip (vertices (stringGraph g)) [Sms, Device] }
          in case parse (renderAccountGraph ag) of
               Left e -> ["parse error: " ++ e]
               Right ag' ->
                 assertEqual "vertices" (vertices (agGraph ag)) (vertices (agGraph ag'))
                 ++ assertEqual "definitions" (definitions ag) (definitions ag')
                 ++ assertEqual "init" (agInit ag) (agInit ag')
                 ++ assertEqual "attackers" (agAttackers ag) (agAttackers ag')
                 ++ assertEqual "kinds" (agKinds ag) (agKinds ag')
                 ++ assertEqual "access to every vertex"
                      [sort (map sort (minAccessTo (agGraph ag) x)) | x <- vertices (agGraph ag)]
                      [sort (map sort (minAccessTo (agGraph ag') x)) | x <- vertices (agGraph ag')]
      ]
  ]
  where
    stringGraph (G vs es cs) =
      G [V [x] | V x <- vs] [E (V [s]) (V [t]) (C [c]) | E (V s) (V t) (C c) <- es] [C [c] | C c <- cs]
    noDuplicates g = let ds = [(t, ss) | (t, ss, _) <- definitions (AccountGraph (stringGraph g) Nothing [] [] [])]
                     in length ds == length (nub ds)
    -- the graph without colour names: (target, sources, recovery) per target and colour
    definitions ag =
      sort [ (t, sort [s | E s _ _ <- es], all (`elem` agRecovery ag) es)
           | (t, c) <- nub [(edgeTarget e, edgeColor e) | e <- edges (agGraph ag)]
           , let es = [e | e <- edges (agGraph ag), edgeTarget e == t, edgeColor e == c] ]
