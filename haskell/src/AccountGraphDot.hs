-- | Draw account graphs with Graphviz.
--
-- 'renderDot' produces a Graphviz @dot@ document:
--
-- * vertices in V_init (see 'initOrRoots') are shaded, rounded boxes; all
--   other vertices are plain boxes;
-- * each colour gets a line colour from 'dotPalette' (in files, colour n is
--   the n-th definition of a target, so alternatives are told apart);
-- * several edges of the same colour into the same vertex (all of them are
--   needed) first meet in a small @&@ junction, which then has one edge to
--   the target; separate arrows into a vertex are alternatives;
-- * recovery edges are dashed;
-- * edges on a cycle are thick (see 'onCycle'). Into a junction, the edge
--   from a source is thick when that source is on a cycle with the target;
--   out of it, when any of its sources is.
--
-- 'renderAnalysedDot' draws the same graph and writes the analysis into the
-- boxes (see "AccountGraphAnalysis"):
--
-- * accounts: the access base, the sets of it that need recovery, the lockout
--   base, and whether their own recovery is redundant (the last two only for
--   accounts with access from V_init), the attackers for whom recovery is
--   a backdoor into them, and what they ask for in vain ('enoughAlone');
-- * credentials (V_init): the accounts they open on their own, and the
--   accounts that losing them alone locks out;
-- * a title with the graph's name, and a note on thick lines if there are
--   cycles.
module AccountGraphDot
  ( renderDot
  , renderAnalysedDot
  , dotPalette
  ) where

import AccountAccessGraphs
import AccountGraphAnalysis
import AccountGraphFile

import Data.List (intercalate, nub)
import qualified Data.Map as Map

-- | Line colours, assigned to the graph's colours in order and reused when
-- there are more colours than entries. Okabe–Ito palette (readable with
-- colour blindness), without its yellow, which is too light on white.
dotPalette :: [String]
dotPalette = ["#0072B2", "#D55E00", "#009E73", "#CC79A7", "#E69F00", "#56B4E9", "#000000", "#999999"]

-- | Render a graph as a Graphviz document. The first argument is the graph's
-- name (for example the file name).
renderDot :: String -> AccountGraph -> String
renderDot = render False

-- | Like 'renderDot', with the analysis written into the boxes.
renderAnalysedDot :: String -> AccountGraph -> String
renderAnalysedDot = render True

render :: Bool -> String -> AccountGraph -> String
render analysed title ag = unlines $
  [ "digraph " ++ quote title ++ " {"
  , "  rankdir=LR;"
  , "  node [fontname=\"Helvetica\", fontsize=11];"
  , "  edge [fontname=\"Helvetica\", fontsize=9];"
  ]
  ++ [ "  labelloc=t; fontname=\"Helvetica\"; fontsize=12;\n  label=<" ++ graphLabel ++ ">;" | analysed ]
  ++ [ "" ]
  ++ [ "  " ++ vid x ++ " [label=" ++ nodeLabel x ++ ", " ++ vertexStyle x ++ "];" | x <- nodes ]
  ++ [ "" ]
  ++ concat (zipWith groupLines junctionNumbers groups)
  ++ [ "}" ]
  where
    g = agGraph ag
    -- vertices of edges that are missing from the vertex list are drawn too
    nodes = nub (vertices g ++ concat [[edgeSource e, edgeTarget e] | e <- edges g])
    ids = Map.fromList (zip nodes [1 :: Int ..])
    vid x = "v" ++ show (ids Map.! x)

    vInit = initOrRoots ag
    vertexStyle x
      | x `elem` vInit = "shape=box, style=\"rounded,filled\", fillcolor=\"#eef3fb\", color=\"#4a6fa5\""
      | otherwise = "shape=box, color=\"#333333\""

    palette = Map.fromList (zip (nub (colors g ++ map edgeColor (edges g))) (cycle dotPalette))
    lineColour c = palette Map.! c

    -- edges grouped by (target, colour), in order of first appearance
    -- (source, recovery edge?, on a cycle?)
    groups =
      [ (t, c, [ (edgeSource e, e `elem` agRecovery ag, onCycle g e)
               | e <- edges g, edgeTarget e == t, edgeColor e == c ])
      | (t, c) <- nub [(edgeTarget e, edgeColor e) | e <- edges g] ]
    -- junctions are numbered j1, j2, ... in order; single-source groups have none
    junctionNumbers = tail (scanl (\n (_, _, ss) -> if length ss > 1 then n + 1 else n) (0 :: Int) groups)

    groupLines _ (t, c, [(s, rec, cyc)]) =
      [ edgeLine (vid s) (vid t) (coloured c ++ dashedIf rec ++ thickIf cyc) ]
    groupLines j (t, c, sources) =
      let jid = "j" ++ show j
          col = quote (lineColour c)
      in ("  " ++ jid ++ " [shape=circle, label=\"&\", width=0.25, fixedsize=true, style=filled, "
            ++ "fillcolor=" ++ col ++ ", color=" ++ col ++ ", fontcolor=white, fontsize=9];")
         : [ edgeLine (vid s) jid (["color=" ++ col, "arrowhead=none"] ++ dashedIf rec ++ thickIf cyc)
           | (s, rec, cyc) <- sources ]
         ++ [ edgeLine jid (vid t) (coloured c ++ dashedIf (and [rec | (_, rec, _) <- sources])
                                   ++ thickIf (or [cyc | (_, _, cyc) <- sources])) ]

    coloured c = let col = quote (lineColour c)
                 in ["color=" ++ col]
    dashedIf rec = ["style=dashed" | rec]
    thickIf cyc = ["penwidth=2.5" | cyc]
    edgeLine from to attrs = "  " ++ from ++ " -> " ++ to ++ " [" ++ intercalate ", " attrs ++ "];"

    name (V n) = n

    -- analysis
    reports = analyseAccounts ag
    credentials = analyseCredentials ag reports
    nodeLabel x
      | not analysed = quote (name x)
      | otherwise = "<<b>" ++ html (name x) ++ "</b><br/>" ++ concatMap infoLine (info x) ++ ">"
    info x =
      concat [accountInfo r | r <- reports, arAccount r == x]
      ++ concat [credentialInfo c | c <- credentials, crCredential c == x]
    accountInfo r =
      [ case [s | s <- arAccess r, s `notElem` arViaRecovery r] of
          [] | null (arAccess r) -> (warn, "no access from V_init")
             | otherwise -> (normal, "access: only via recovery")
          base -> (normal, "access: " ++ showBase base) ]
      ++ [ (warn, "via recovery: " ++ showBase (arViaRecovery r)) | not (null (arViaRecovery r)) ]
      -- without access, there is nothing to be locked out of
      ++ [ (normal, "lockout: " ++ if null (arLockout r) then "none" else showBase (arLockout r))
         | accessible ]
      ++ [ (caution, "recovery redundant") | accessible, arRecoveryRedundant r == Just True ]
      ++ [ (warn, "backdoor for: " ++ intercalate ", " (arBackdoorFor r)) | not (null (arBackdoorFor r)) ]
      ++ [ (caution, name u ++ " alone is enough (adds nothing: " ++ names rest ++ ")") | (u, rest) <- arEnoughAlone r ]
      where accessible = not (null (arAccess r))
    credentialInfo c =
      [ (warn, "opens alone: " ++ names (crOpens c)) | not (null (crOpens c)) ]
      ++ [ (caution, "loss locks out: " ++ names (crLocksOut c)) | not (null (crLocksOut c)) ]
    infoLine (colour, text) =
      "<font point-size=\"9\" color=\"" ++ colour ++ "\">" ++ wrapped text ++ "</font><br align=\"left\"/>"
    -- long lines are broken between sets or names and indented
    wrapped text = intercalate "<br align=\"left\"/>&#160;&#160;&#160;&#160;" (map html (breakLine text))
    normal = "#444444"
    warn = "#B03A2E"
    caution = "#A65A00"
    showBase base = unwords ["{" ++ intercalate ", " (map name set) ++ "}" | set <- base]
    names = intercalate ", " . map name

    graphLabel =
      "<b>" ++ html title ++ "</b>"
      ++ (if hasCycle g
            then "<br/><font point-size=\"10\" color=\"#444444\">thick lines: on a cycle</font>"
            else "")

-- | Break a line into pieces of at most about 48 characters, only after
-- "} " or ", ", so never inside a name. A longer piece stays whole.
breakLine :: String -> [String]
breakLine text = go (chunks text)
  where
    width = 48
    go [] = []
    go (c : cs) = let (line, rest) = fill c cs in trimEnd line : go rest
    fill acc (c : cs) | length acc + length c <= width = fill (acc ++ c) cs
    fill acc cs = (acc, cs)
    trimEnd = reverse . dropWhile (== ' ') . reverse
    -- pieces that end after "} " or ", "
    chunks [] = []
    chunks s = let (piece, rest) = splitAfterBreak s in piece : chunks rest
    splitAfterBreak s = case s of
      ('}' : ' ' : rest) -> ("} ", rest)
      (',' : ' ' : rest) -> (", ", rest)
      (ch : rest) -> let (p, r) = splitAfterBreak rest in (ch : p, r)
      [] -> ([], [])

-- | Text for a Graphviz HTML-like label.
html :: String -> String
html = concatMap esc
  where
    esc '&' = "&amp;"
    esc '<' = "&lt;"
    esc '>' = "&gt;"
    esc '"' = "&quot;"
    esc ch = [ch]

-- | A double-quoted Graphviz string.
quote :: String -> String
quote s = "\"" ++ concatMap esc s ++ "\""
  where
    esc '"' = "\\\""
    esc '\\' = "\\\\"
    esc '\n' = "\\n"
    esc ch = [ch]
