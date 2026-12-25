import core
open Lean System

namespace Sim

-- Compiled as module platform by run.ps1 with --root=windows.
def tree := readTree "./windows/document.cjs"

-- UI Automation exposes single-line and multiline edits with the same role.
def matchesRole (n : Json) (role : String) : Bool :=
  let actual := field n "role"
  actual == role || (role == "AXTextArea" && actual == "AXTextField") ||
    (role == "AXPopUpButton" && actual == "AXComboBox")

def matchesLabel (n : Json) (label : String) : Bool :=
  if label.isEmpty then (field n "title").isEmpty && (field n "description").isEmpty
  else named n label

def webAreaPath : Journey String := do
  let roots := scan (← tree) "" false (fun n => field n "role" == "AXWebArea")
  let some web := roots[0]? | throw <| IO.userError "Missing browser WebArea"
  return web.path

private def windowsPicker : Journey (Option Json) := do
  return (← nativeMatches "AXWindow" 3).find? fun n => field n "title" == "Open"

private def chooseWindowsFile (path : String) : Journey Unit := do
  for _ in [:25] do
    if (← windowsPicker).isSome then break
    IO.sleep 120
  let some dialog ← windowsPicker | throw <| IO.userError "Missing Windows Open dialog"
  let dialogPath := field dialog "path" ++ "."
  let fields ← nativeMatches "AXTextField" 6
  let some input := fields.find? (fun n => (field n "path").startsWith dialogPath && named n "File name:")
    | throw <| IO.userError "Missing File name field in Open dialog"
  let target := field input "path"
  discard <| ax "set-value" #["--path",target,"--value",path]
  let current ← ax "inspect" #["--path",target]
  require (named current "File name:" && field current "value" == path) "File name mismatch"
  let reply ← ax "find" #["--role","AXButton","--title","Open","--depth","5","--limit","20"]
  let buttons := (reply.getObjValAs? (Array Json) "matches").toOption.getD #[]
  let some button := buttons.find? (fun n => (field n "path").startsWith dialogPath &&
      !(field n "path" |>.drop dialogPath.length |>.toString |>.contains ".") && named n "Open")
    | throw <| IO.userError "Missing Open dialog confirmation button"
  discard <| ax "press" #["--path",field button "path","--expect-description","Open",
    "--require-value-path",target,"--require-value",path]
  for _ in [:25] do
    if (← windowsPicker).isNone then
      -- Chrome rebuilds the editor after the native dialog is dismissed.
      IO.sleep 550
      return
    IO.sleep 120
  throw <| IO.userError "Windows file picker stayed open"

def chooseFile (name : String) : Journey Unit := do
  let path := ((← read).dir / name).toString
  try return ← chooseWindowsFile path
  catch e =>
    -- A modal Open dialog would block navigation in every later case.
    try
      if (← windowsPicker).isSome then key "escape"
    catch _ => pure ()
    throw e

/-- Validate the visible text at a specific link even when UIA omits its text children. -/
private def windowsLink (text route : String) (accept : Json → Bool := fun _ => true) : Journey Hit := do
  let s ← read
  let href := s.base ++ route
  let root ← tree
  let some web := (scan root "" false (fun n => field n "role" == "AXWebArea"))[0]?
    | throw <| IO.userError "Missing browser WebArea"
  let links := scan web.node "" true fun n =>
    field n "role" == "AXLink" && field n "value" == href && accept n
  for link in links do
    let visible ← shell "pwsh.exe" #["-NoProfile","-NonInteractive","-File","./windows/link-text.ps1",
      s.pid,s.base,link.path,href]
    if (visible.splitOn "\n").any (fun line => line.trimAscii.toString == text) then
      return ⟨web.path ++ "." ++ link.path,link.node⟩
  throw <| IO.userError s!"Missing visible link text {text} at {route}"

def seeLinkText (text route : String) : Journey Unit := do
  discard <| windowsLink text route

def mentionLink (name route : String) (accept : Json → Bool) : Journey Hit :=
  windowsLink name route accept

def readClipboard : IO String :=
  shell "pwsh.exe" #["-NoProfile","-NonInteractive","-Command","[Console]::Write((Get-Clipboard -Raw))"]

end Sim
