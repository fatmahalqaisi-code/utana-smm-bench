import core
open Lean System

namespace Sim

-- Default macOS implementation. The shell runner compiles this module.
def tree := readTree ""

def matchesRole (n : Json) (role : String) := field n "role" == role
def matchesLabel (n : Json) (label : String) := label.isEmpty || named n label

def webAreaPath : Journey String := do
  let some web := (← nativeMatches "AXWebArea" 14)[0]? | throw <| IO.userError "Missing browser WebArea"
  return field web "path"

def chooseFile (name : String) : Journey Unit := do
  let path := ((← read).dir / name).toString
  for _ in [:30] do
    if !(← nativeMatches "AXSheet" 5).isEmpty then break
    IO.sleep 150
  require (!(← nativeMatches "AXSheet" 5).isEmpty) "File picker did not appear"
  key "command+shift+g"
  for _ in [:25] do
    if field (← ax "focused") "role" == "AXTextField" then break
    IO.sleep 100
  require (field (← ax "focused") "role" == "AXTextField") "Go to Folder field did not receive focus"
  key "command+a"
  discard <| ax "paste" #["--text",path]
  IO.sleep 350
  key "enter"
  IO.sleep 450
  let sheet := (← nativeMatches "AXSheet" 5)[0]?
  if let some dialog := sheet then
    let reply ← ax "find" #["--title","Open","--role","AXButton","--depth","10","--limit","30"]
    let buttons := (reply.getObjValAs? (Array Json) "matches").toOption.getD #[]
    let some button := buttons.find? (fun b => named b "Open" && (field b "path").startsWith (field dialog "path" ++ ".")) | throw <| IO.userError "File picker Open button missing"
    discard <| ax "press" #["--path",field button "path"]
  for _ in [:25] do
    if (← nativeMatches "AXSheet" 5).isEmpty then return
    IO.sleep 100
  throw <| IO.userError s!"File picker did not accept {name}"

def seeLinkText (text _route : String) : Journey Unit := do
  discard <| locateIn tree text (named · text)

def mentionLink (name _route : String) (accept : Json → Bool) : Journey Hit :=
  locateIn tree ("linked mention " ++ name) fun n =>
    field n "role" == "AXLink" && accept n &&
    !(scan n "" true (fun child => field child "role" == "AXStaticText" && named child name)).isEmpty

def readClipboard : IO String := shell "pbpaste" #[]

end Sim
