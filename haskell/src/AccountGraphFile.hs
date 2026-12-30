-- | Account access graphs in files: JSON, the same files the web page saves.
--
-- > {
-- >   "format": 1,
-- >   "description": "An e-mail account and a bank account.",
-- >   "things": [
-- >     {"name": "mail", "kind": "account", "ways": [{"with": ["pwd_mail"]}]},
-- >     {"name": "pwd_mail", "kind": "password", "held": true},
-- >     {
-- >       "name": "bank",
-- >       "kind": "account",
-- >       "description": "Main bank.",
-- >       "ways": [
-- >         {"with": ["pwd_bank", "phone"], "note": "app on the phone"},
-- >         {"with": ["mail"], "recovery": true},
-- >         {"with": ["passport"], "recovery": true, "off": true}
-- >       ]
-- >     },
-- >     {"name": "pwd_bank", "kind": "password", "held": true},
-- >     {"name": "phone", "kind": "device", "held": true},
-- >     {"name": "passport", "held": true}
-- >   ],
-- >   "attackers": [{"name": "thief", "holds": ["phone"]}]
-- > }
--
-- * @things@ are the vertices, in this order. A name is any text that is
--   not empty and has no control characters, and two things cannot have the
--   same name.
-- * @kind@ is @account@, or what the thing is when it is not an account:
--   @credential@, @password@, @sms@ (a phone number that receives codes),
--   @secret@ (a weak secret such as security questions) or @device@. Kinds
--   bring attackers of their own (see "AccountGraphAnalysis"). A thing
--   without a kind is an account if it has ways in.
-- * @held@: you hold it to begin with, it is in V_init.
-- * @ways@ are the ways into the thing: every way gives access with all the
--   things it lists (@with@). The n-th way into a thing that is not @off@
--   gets colour @"n"@: an edge of that colour from each of its things. The
--   edges of a @recovery@ way are recovery edges (E_rec). A way that is
--   @off@ is not in the graph. Two ways into a thing with the same things
--   are an error, unless one is off.
-- * @attackers@ get hold of the things they list: credentials, or accounts
--   they have taken over. An attacker who holds nothing is an error.
-- * @description@ and @note@ are text for people; the analysis does not
--   read them.
--
-- Fields that are empty or false may be left out; other fields are an
-- error.
module AccountGraphFile
  ( AccountGraph (..)
  , Thing (..)
  , Way (..)
  , buildAccountGraph
  , parseAccountGraph
  , readAccountGraphFile
  , loadAccountGraph
  , renderAccountGraph
  , initOrRoots
  , Kind (..)
  , kindName
  , kindOf
  ) where

import AccountAccessGraphs
import Json

import Data.Char (isControl)
import Data.List (intercalate, nub, sort)
import Data.Maybe (fromMaybe)

-- | A graph as read from a file.
data AccountGraph = AccountGraph
  { agGraph    :: Graph String String
  , agInit     :: Maybe [Vertex String]
    -- ^ the vertices you hold; a file always gives them. 'Nothing' (in
    -- graphs made in code): the vertices without incoming edges
  , agRecovery :: [Edge String String]
    -- ^ the edges of recovery ways; a subset of the graph's edges
  , agAttackers :: [(String, [Vertex String])]
    -- ^ every attacker's name and what they hold
  , agKinds :: [(Vertex String, Kind)]
    -- ^ the vertices with a kind other than account, in vertex order
  } deriving Show

-- | What a vertex is, when the structure of the graph does not say enough.
data Kind = Credential | Password | Sms | WeakSecret | Device
  deriving (Eq, Ord, Show, Enum, Bounded)

-- | The name of a kind in files.
kindName :: Kind -> String
kindName k = case k of
  Credential -> "credential"
  Password -> "password"
  Sms -> "sms"
  WeakSecret -> "secret"
  Device -> "device"

kindOf :: AccountGraph -> Vertex String -> Maybe Kind
kindOf ag x = lookup x (agKinds ag)

-- | The initial vertices: those you hold, or, for a graph without them, the
-- vertices that have no incoming edges (the credentials).
initOrRoots :: AccountGraph -> [Vertex String]
initOrRoots ag = fromMaybe roots (agInit ag)
  where
    g = agGraph ag
    roots = [x | x <- vertices g, not (hasIncomingEdge g x)]

-- | A thing of a file: its name, its kind ('Nothing': an account, or nothing
-- in particular), whether you hold it, and the ways into it.
data Thing = Thing
  { thingName :: String
  , thingKind :: Maybe Kind
  , thingHeld :: Bool
  , thingWays :: [Way]
  } deriving (Eq, Show)

-- | A way into a thing: all of its sources together.
data Way = Way
  { waySources :: [String]
  , wayRecovery :: Bool
  , wayOff :: Bool
  } deriving (Eq, Show)

-- | Read and parse a graph file. Errors come one per line, each starting
-- with the file name.
readAccountGraphFile :: FilePath -> IO (Either String AccountGraph)
readAccountGraphFile path = parseAccountGraph path <$> readFile path

-- | Like 'readAccountGraphFile', but throws an 'IOError' on a parse error.
-- Handy in GHCi: @g <- loadAccountGraph "examples/bank.json"@.
loadAccountGraph :: FilePath -> IO AccountGraph
loadAccountGraph path = readAccountGraphFile path >>= either (ioError . userError) pure

-- | Parse the contents of a graph file. The first argument is the file name
-- used in error messages: @file:line: message@ for a text that is not JSON,
-- @file: message@ for what is wrong in the graph.
parseAccountGraph :: FilePath -> String -> Either String AccountGraph
parseAccountGraph path text = case parseJson text of
  Left (n, msg) -> Left (path ++ ":" ++ show n ++ ": " ++ msg)
  Right json -> case decode json >>= uncurry buildAccountGraph of
    Left errs -> Left (intercalate "\n" [path ++ ": " ++ e | e <- errs])
    Right ag -> Right ag

-- | The graph of things and attackers (name, what they hold), or what is
-- wrong with them.
buildAccountGraph :: [Thing] -> [(String, [String])] -> Either [String] AccountGraph
buildAccountGraph things attackers
  | null errors = Right AccountGraph
      { agGraph = G (map V names) [e | (e, _) <- edgeList] [C (show n) | n <- [1 .. maximum (0 : map (length . live) things)]]
      , agInit = Just [V (thingName t) | t <- things, thingHeld t]
      , agRecovery = [e | (e, True) <- edgeList]
      , agAttackers = [(a, map V hs) | (a, hs) <- attackers]
      , agKinds = [(V (thingName t), k) | t <- things, Just k <- [thingKind t]]
      }
  | otherwise = Left errors
  where
    names = map thingName things
    live t = [w | w <- thingWays t, not (wayOff w)]
    edgeList = [ (E (V s) (V (thingName t)) (C (show n)), wayRecovery w)
               | t <- things, (n, w) <- zip [1 :: Int ..] (live t), s <- waySources w ]
    errors = twice "the thing" names
      ++ [ "the thing " ++ show n ++ ": a name is text without control characters" | n <- names, not (validName n) ]
      ++ concatMap wayErrors things
      ++ twice "the attacker" (map fst attackers)
      ++ concat [ ["the attacker " ++ show a ++ " holds nothing" | null hs]
                  ++ ["the attacker " ++ show a ++ " holds " ++ show h ++ ", which is not a thing" | h <- nub hs, h `notElem` names]
                  ++ ["the attacker " ++ show a ++ ": a name is text without control characters" | not (validName a)]
                | (a, hs) <- attackers ]
    wayErrors t =
      [ about ++ "a way with nothing" | w <- thingWays t, null (waySources w) ]
      ++ [ about ++ "a way with " ++ show s ++ ", which is not a thing" | w <- thingWays t, s <- nub (waySources w), s `notElem` names ]
      ++ [ about ++ "a way with " ++ show s ++ " twice" | w <- thingWays t, s <- nub (waySources w), length (filter (== s) (waySources w)) > 1 ]
      ++ [ about ++ "two ways in with " ++ intercalate " + " (waySources w) ++ " (switch one off)"
         | (i, w) <- zip [0 :: Int ..] (live t), any (same w) (take i (live t)) ]
      where about = thingName t ++ ": "
    same a b = sort (nub (waySources a)) == sort (nub (waySources b))
    twice what xs = [what ++ " " ++ show x ++ " comes twice" | (i, x) <- zip [0 :: Int ..] xs, x `elem` take i xs]

validName :: String -> Bool
validName n = not (null n) && not (any isControl n)

------------------------------------------------------------------------------
-- Reading the JSON

type Result a = Either [String] a

-- | All the results, or all their errors.
collect :: [Result a] -> Result [a]
collect rs = case concat [e | Left e <- rs] of
  [] -> Right [x | Right x <- rs]
  errs -> Left errs

decode :: JSON -> Result ([Thing], [(String, [String])])
decode json = do
  fields <- object "the file" ["format", "description", "things", "attackers"] json
  case lookup "format" fields of
    Just (Number 1) -> Right ()
    Nothing -> Left ["no \"format\": not a graph file"]
    Just v -> Left ["a graph file of another version (format " ++ encode v ++ "), this reads format 1"]
  _ <- optional (text "the description") "description" fields
  things <- maybe (Left ["no \"things\": not a graph file"]) (list "things" thing) (lookup "things" fields)
  attackers <- maybe (Right []) (list "attackers" attacker) (lookup "attackers" fields)
  pure (things, attackers)
  where
    thing i v = do
      let at = "things[" ++ show i ++ "]"
      fs <- object at ["name", "kind", "held", "description", "ways"] v
      name <- required (text (at ++ ": the name")) "name" fs at
      let about = at ++ " (" ++ name ++ ")"
      kind <- optional (kindField about) "kind" fs
      held <- optional (bool (about ++ ": held")) "held" fs
      _ <- optional (text (about ++ ": the description")) "description" fs
      ways <- optional (list (about ++ ": ways") (way about)) "ways" fs
      pure (Thing name (fromMaybe Nothing kind) (fromMaybe False held) (fromMaybe [] ways))
    way about i v = do
      let at = about ++ ": ways[" ++ show i ++ "]"
      fs <- object at ["with", "recovery", "note", "off"] v
      sources <- required (list (at ++ ": with") (const (text (at ++ ": with")))) "with" fs at
      recovery <- optional (bool (at ++ ": recovery")) "recovery" fs
      _ <- optional (text (at ++ ": the note")) "note" fs
      off <- optional (bool (at ++ ": off")) "off" fs
      pure (Way sources (fromMaybe False recovery) (fromMaybe False off))
    attacker i v = do
      let at = "attackers[" ++ show i ++ "]"
      fs <- object at ["name", "description", "holds"] v
      name <- required (text (at ++ ": the name")) "name" fs at
      _ <- optional (text (at ++ ": the description")) "description" fs
      holds <- required (list (at ++ " (" ++ name ++ "): holds") (const (text (at ++ ": holds")))) "holds" fs at
      pure (name, holds)
    kindField at v = case v of
      String "account" -> Right Nothing
      String k | Just kind <- lookup k [(kindName x, x) | x <- [minBound .. maxBound]] -> Right (Just kind)
      _ -> Left [at ++ ": unknown kind " ++ encode v ++ " (expected account, "
                 ++ intercalate ", " (map kindName [minBound .. maxBound :: Kind]) ++ ")"]

object :: String -> [String] -> JSON -> Result [(String, JSON)]
object at keys v = case v of
  Object fs -> case [k | (k, _) <- fs, k `notElem` keys] of
    [] -> Right fs
    unknown -> Left [at ++ ": unknown field " ++ show k ++ " (expected " ++ intercalate ", " keys ++ ")" | k <- unknown]
  _ -> Left [at ++ ": expected an object {…}, found " ++ encode v]

list :: String -> (Int -> JSON -> Result a) -> JSON -> Result [a]
list at item v = case v of
  Array xs -> collect (zipWith item [0 ..] xs)
  _ -> Left [at ++ ": expected a list […], found " ++ encode v]

text :: String -> JSON -> Result String
text _ (String s) = Right s
text at v = Left [at ++ ": expected text in double quotes, found " ++ encode v]

bool :: String -> JSON -> Result Bool
bool _ (Bool b) = Right b
bool at v = Left [at ++ ": expected true or false, found " ++ encode v]

optional :: (JSON -> Result a) -> String -> [(String, JSON)] -> Result (Maybe a)
optional f key fs = maybe (Right Nothing) (fmap Just . f) (lookup key fs)

required :: (JSON -> Result a) -> String -> [(String, JSON)] -> String -> Result a
required f key fs at = maybe (Left [at ++ ": no " ++ show key]) f (lookup key fs)

------------------------------------------------------------------------------
-- Writing

-- | Write a graph as a file. Things come in vertex order; the edges into a
-- thing of one colour become a way, in order of first appearance, marked as
-- recovery if all its edges are recovery edges. A vertex without a kind but
-- with incoming edges is an account. Without 'agInit', the vertices without
-- incoming edges are held. 'parseAccountGraph' reads the result back to the
-- same graph up to the names of the colours, provided that no two colours
-- into a vertex have the same sources and that for each target and colour
-- either all or none of the edges are recovery edges.
renderAccountGraph :: AccountGraph -> String
renderAccountGraph ag = pretty $ Object $
  [ ("format", Number 1)
  , ("things", Array (map thing (vertices g)))
  ] ++ [ ("attackers", Array [Object [("name", String a), ("holds", Array (map vertex xs))] | (a, xs) <- agAttackers ag])
       | not (null (agAttackers ag)) ]
  where
    g = agGraph ag
    vertex (V n) = String n
    thing x = Object $
      [("name", vertex x)]
      ++ [ ("kind", String k)
         | Just k <- [fmap kindName (kindOf ag x) `orElse` (if hasIncomingEdge g x then Just "account" else Nothing)] ]
      ++ [ ("held", Bool True) | x `elem` initOrRoots ag ]
      ++ [ ("ways", Array (map way ways)) | let ways = waysInto x, not (null ways) ]
    waysInto x =
      [ es | c <- nub [edgeColor e | e <- edges g, edgeTarget e == x]
           , let es = [e | e <- edges g, edgeTarget e == x, edgeColor e == c] ]
    way es = Object $ [("with", Array [vertex s | E s _ _ <- es])]
      ++ [ ("recovery", Bool True) | all (`elem` agRecovery ag) es ]
    orElse a b = maybe b Just a
