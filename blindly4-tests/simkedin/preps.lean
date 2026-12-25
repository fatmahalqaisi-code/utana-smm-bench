import platform
open Lean System

/- Both runners compile core → platform → preps and run the same tests.lean.
   Use ./run.sh on macOS or ./windows/run.ps1 -All on Windows.
   Optional overrides: BLINDLY4_BIN, SIMKEDIN_DIR, CHROME_BIN and CASE
   (comma-separated case-name substrings). Each run uses a temporary Chrome
   profile and a fresh g1 server. -/
namespace Sim

def profile := "/in/muhammad-ali-3b773b240/"
def activity (tab : String) := profile ++ "recent-activity/" ++ tab ++ "/"
def source := "/feed/update/post2/"
def sourceText := "Last-mile delivery and warehouse planning are priorities for our next quarter."
def imageName := "handover.svg"

def visit (route : String) : Journey Unit := do
  let url := (← read).base ++ route
  for _ in [:3] do
    discard <| ax "activate"
    key "command+l"
    let bar ← ax "focused"
    if field bar "role" == "AXTextField" && (field bar "title" == "Address and search bar" || field bar "description" == "Address and search bar") then
      key "command+a"
      discard <| ax "paste" #["--text",url]
      let entered := field (← ax "focused") "value"
      if entered == url || "http://" ++ entered == url then
        key "enter"
        IO.sleep 450
        return
    key "escape"
  throw <| IO.userError s!"Could not enter local URL {url} into Chrome"


def reload : Journey Unit := do
  key "command+r"
  IO.sleep 350

def locate := locateIn tree

def see (label : String) : Journey Unit := do
  discard <| locate label (named · label)

def absent (label : String) : Journey Unit := do
  require ((scan (← tree) "" false (named · label)).isEmpty) s!"Unexpected AX evidence: {label}"

/-- An OS help tag can temporarily precede the Chrome window in the application tree.
    For local discovery tests recheck the control identity before focusing it.
    Cross-app replays keep literal paths and never use this recovery. -/
def focusHit (h : Hit) : Journey Unit := do
  let suffix := String.intercalate "." (h.path.splitOn ".").tail!
  let paths := [h.path,"0." ++ suffix,"1." ++ suffix]
  for path in paths do
    try
      let n ← ax "inspect" #["--path",path]
      if field n "role" == field h.node "role" && field n "title" == field h.node "title" && field n "description" == field h.node "description" then
        discard <| ax "focus" #["--path",path]
        return
    catch _ => pure ()
  throw <| IO.userError s!"Control moved before focus: {field h.node "role"} {field h.node "title"}"

def activate (h : Hit) : Journey Unit := do
  focusHit h
  key (if field h.node "role" == "AXButton" then "space" else "enter")

def press (label : String) : Journey Unit := do
  activate (← locate label fun n => named n label && ["AXButton","AXLink","AXMenuItem","AXPopUpButton"].contains (field n "role"))

def fill (role label value : String) : Journey Unit := do
  let h ← locate (role ++ " " ++ label) fun n =>
    matchesRole n role && matchesLabel n label
  focusHit h
  key "command+a"
  discard <| ax "paste" #["--text",value]

/-- These web-relative paths come from the captured LinkedIn and SimKedin controls.
    Check both role and name at the exact path before sending the key. -/
inductive Anchor | composer | apply | note | avatar | cover | intro | reaction | submitComment
def pressAnchor (control : Anchor) : Journey Unit := do
  let (suffix,role,label) := match control with
    | .composer => ("0.5.0.1.0.0.1","AXButton","Start a post")
    | .apply    => ("0.5.1.2.0.7","AXButton","Easy Apply to this job")
    | .note     => ("0.1.2","AXLink","Add a note")
    | .avatar   => ("0.5.0.0.0.0.0.2","AXLink","Profile photo")
    | .cover    => ("0.5.0.0.0.0.0.1.0","AXButton","Edit background image")
    | .intro    => ("0.5.0.0.0.0.0.3","AXLink","Edit intro")
    | .submitComment => ("0.5.0.1.0.0.19.0","AXButton","Comment")
    | .reaction => ("0.5.0.1.0.0.8","AXButton","Reaction button state: no reaction")
  let path := (← webAreaPath) ++ "." ++ suffix
  let n ← ax "inspect" #["--path",path]
  require (field n "role" == role && named n label) s!"Expected {role} {label} at {path}"
  activate ⟨path,n⟩

def checkedProfilePDF : Journey Unit := do
  let file := (← read).dir / "Profile.pdf"
  for _ in [:24] do
    if ← file.pathExists then
      let bytes ← IO.FS.readBinFile file
      require (bytes.extract 0 5 == "%PDF-".toUTF8 && bytes.size > 300) "Invalid profile PDF"
      return
    IO.sleep 150
  throw <| IO.userError "Chrome did not download Profile.pdf"

def expectedImage : Journey String := do
  let path := ((← read).dir / imageName).toString
  shell "node" #["-e","process.stdout.write(require('node:fs').readFileSync(process.argv[1]).toString('base64'))",path]

/-- Profile image bytes are decorative and have no AX description. Pair a visible
    reloaded profile control with an independent persisted-file content check. -/
def imageStored (kind : String) : Journey Unit := do
  let s ← read
  let state ← IO.ofExcept <| Json.parse (← IO.FS.readFile (s.dir / "state.json"))
  let img := (((state.getObjValD "profile").getObjValD "images").getObjValD kind)
  let expected ← expectedImage
  require (field img "name" == imageName && field img "data" == "data:image/svg+xml;base64," ++ expected.trimAscii.toString) s!"Wrong {kind} file"

def setClock (dir : FilePath) (seconds : Nat) : IO Unit := do
  IO.FS.writeFile (dir / "timeMachine.tmp") s!"now = {seconds}\n"
  IO.FS.rename (dir / "timeMachine.tmp") (dir / "timeMachine.toml")

def oneSecondBeforeDue : Journey Unit := do
  setClock (← read).dir 1925197199

def advanceToDue : Journey Unit := do
  setClock (← read).dir 1925197200

def assertRoute (route : String) : Journey Unit := do
  key "command+l"
  try
    let url := field (← ax "focused") "value"
    let expected := (← read).base ++ route
    require (url == expected || "http://" ++ url == expected) s!"Expected {expected}, reached {url}"
  finally key "escape"

/-- Select the action in the smallest AX group containing the specified evidence. -/
def pressInRow (marker label : String) : Journey Unit := do
  let roleIs (n : Json) := field n "role" == "AXButton" || field n "role" == "AXLink"
  let h ← locate marker (named · marker)
  let root ← tree
  let mut parts := h.path.splitOn "."
  while !parts.isEmpty do
    let mut n := root
    for part in parts do
      let children := (n.getObjValAs? (Array Json) "children").toOption.getD #[]
      n := children[part.toNat!]?.getD Json.null
    let hits := scan n (String.intercalate "." parts) true fun x => roleIs x && named x label
    if hits.size == 1 then return ← activate hits[0]!
    parts := parts.dropLast
  throw <| IO.userError s!"Missing row action {label} for {marker}"

def markedProfile (about : String) : Journey Bool := do
  let h ← locate about (named · about)
  return ["title","value","description"].any fun k => (field h.node k).contains "<prompt>"

def assertAttached (text : String) : Journey Unit := do
  let s ← read
  let state ← IO.ofExcept <| Json.parse (← IO.FS.readFile (s.dir / "state.json"))
  let rows := ["posts","scheduled"].flatMap fun k => ((state.getObjValAs? (Array Json) k).toOption.getD #[]).toList
  let some p := rows.find? (fun p => field p "text" == text) | throw <| IO.userError "Missing publication"
  let expected ← expectedImage
  require (field (p.getObjValD "image") "data" == "data:image/svg+xml;base64," ++ expected.trimAscii.toString) "Incorrect post attachment"

def webHit (suffix : String) : Journey Hit := do
  let path := (← webAreaPath) ++ "." ++ suffix
  return ⟨path, ← ax "inspect" #["--path",path]⟩

def activatePath (suffix role label : String) : Journey Unit := do
  let h ← webHit suffix
  require (field h.node "role" == role && (label.isEmpty || named h.node label)) s!"Unexpected control at {suffix}: {h.node.compress.take 200}"
  activate h

def fillPath (suffix value : String) : Journey Unit := do
  let h ← webHit suffix
  require (["AXTextArea","AXTextField"].contains (field h.node "role")) s!"Expected editable field at {suffix}"
  focusHit h
  key "command+a"
  discard <| ax "paste" #["--text",value]

def lastControl (role label : String) : Journey Hit := do
  let hits := scan (← tree) "" false fun n => matchesRole n role && named n label
  let some h := hits.back? | throw <| IO.userError s!"Missing {role} {label}"
  return h

def chooseMention (entity : String) : Journey Unit := do
  -- Navigate the same suggestions a keyboard user sees, checking the actual
  -- focused entity before accepting a mention.
  for _ in [:8] do
    key "down"
    let option ← ax "focused"
    if (field option "title").startsWith (entity ++ " ") || named option entity then
      key "enter"
      let editor ← ax "focused"
      require ((field editor "value").contains entity) s!"Mention {entity} did not enter the editor"
      return
  throw <| IO.userError s!"Missing mention suggestion: {entity}"


def seeLink (name route : String) : Journey Unit := do
  press name
  assertRoute route

def followMention (name route : String) : Journey Unit := do
  let isMention := fun n => field n "title" == "View company: " ++ name ||
    field n "title" == "View " ++ name ++ "’s profile"
  let h ← mentionLink name route isMention
  activate h
  assertRoute route

def clipboardPost (route : String) : Journey Unit := do
  let copied ← readClipboard
  let base := (← read).base
  require (copied.startsWith (base ++ "/p/")) "Clipboard did not contain a local post share link"
  visit (copied.drop base.length).toString
  assertRoute route
  reload

def fixtureText (postId : String) : Journey String := do
  let s ← read
  let state ← IO.ofExcept <| Json.parse (← IO.FS.readFile (s.dir / "state.json"))
  let posts := (state.getObjValAs? (Array Json) "posts").toOption.getD #[]
  let some post := posts.find? (fun p => field p "id" == postId) | throw <| IO.userError "Missing fixture"
  return field post "text"

def ancestorControl (h : Hit) (label : String) : Journey Hit := do
  let root ← tree
  let mut parts := h.path.splitOn "."
  -- Search the editor or comment row, stopping before adjacent threads.
  for _ in [:3] do
    let mut n := root
    for p in parts do
      n := ((n.getObjValAs? (Array Json) "children").toOption.getD #[])[p.toNat!]?.getD Json.null
    let buttons := scan n (String.intercalate "." parts) true fun x =>
      field x "role" == "AXButton" && (named x label || (field x "title").startsWith (label ++ " "))
    if let some button := buttons.back? then return button
    parts := parts.dropLast
  throw <| IO.userError s!"Missing control {label}"

def pressThreadControl (text label : String) : Journey Unit := do
  let h ← locate text fun n => field n "role" == "AXStaticText" && named n text
  activate (← ancestorControl h label)

def assertThreadControl (text label : String) : Journey Unit := do
  let h ← locate text fun n => field n "role" == "AXStaticText" && named n text
  discard <| ancestorControl h label

def pressEditorControl (label : String) : Journey Unit := do
  activate (← ancestorControl (← lastControl "AXTextArea" "Text editor for creating comment") label)

def storedComments : Journey (Array Json) := do
  let s ← read
  let state ← IO.ofExcept <| Json.parse (← IO.FS.readFile (s.dir / "state.json"))
  let posts := (state.getObjValAs? (Array Json) "posts").toOption.getD #[]
  let some post := posts.find? (fun p => field p "id" == "post4") | throw <| IO.userError "Missing discussion"
  return (post.getObjValAs? (Array Json) "comments").toOption.getD #[]

def verifyParent (body parentText : String) : Journey Unit := do
  let comments ← storedComments
  let some parent := comments.find? (fun c => field c "text" == parentText) | throw <| IO.userError "Missing parent"
  require (comments.any (fun c => field c "text" == body && field c "parent" == field parent "id")) "Wrong reply parent"

def verifyCommentImage (body : String) : Journey Unit := do
  let expected ← expectedImage
  require ((← storedComments).any fun c => field c "text" == body && field (c.getObjValD "image") "data" == "data:image/svg+xml;base64," ++ expected.trimAscii.toString) "Wrong comment attachment"

def runSuite (cases : List Test) : IO Unit := IO.FS.withTempDir fun scratch => do
  let dir ← IO.FS.realPath scratch
  let bin := (← IO.getEnv "BLINDLY4_BIN").getD "../blindly4/.build/release/blindly4"
  let root := (← IO.getEnv "SIMKEDIN_DIR").getD "../../simapp/SimKedin"
  let chrome := (← IO.getEnv "CHROME_BIN").getD "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
  let filter := (← IO.getEnv "CASE").getD ""
  let selected := cases.filter fun c => (filter.splitOn ",").any fun part => c.1.contains part
  require (!selected.isEmpty) s!"No case matched {filter}"
  IO.FS.writeFile (dir / imageName) "<svg xmlns='http://www.w3.org/2000/svg' width='120' height='60'><rect width='120' height='60' fill='teal'/></svg>"
  setClock dir 1925035200  -- 2031-01-01 12:00 UTC
  let server ← IO.Process.spawn {cmd := "node", args := #["server.js"], cwd := some root, stdout := .piped, env := #[("PORT",some "0"),("SIMKEDIN_DATA_DIR",some dir.toString),("SIMKEDIN_CLOCK_FILE",some (dir / "timeMachine.toml").toString),("SIMKEDIN_SEED",some "g1")]}
  try
    let banner ← server.stdout.getLine
    let addr := ((banner.splitOn "http://localhost:").getLast!).splitOn "/" |>.head!
    require (addr.toNat?.isSome) s!"Invalid server startup: {banner}"
    let base := "http://127.0.0.1:" ++ addr
    discard <| shell "curl" #["-fsS",base ++ "/api/profile.pdf","-o",(dir/"Resume.pdf").toString]
    let userData := dir / "chrome"
    IO.FS.createDirAll (userData/"Default")
    let prefs := Json.mkObj [("download",Json.mkObj [("default_directory",toJson dir.toString),("prompt_for_download",toJson false)])]
    IO.FS.writeFile (userData/"Default"/"Preferences") prefs.compress
    let browser ← IO.Process.spawn {cmd := chrome, args := #["--user-data-dir=" ++ userData.toString,"--no-first-run","--no-default-browser-check","--disable-sync","--disable-background-networking","--force-renderer-accessibility","--window-size=1350,900",base ++ "/feed/"], stdout := .null, stderr := .null}
    try
      let s : Session := ⟨bin,toString browser.pid,base,dir⟩
      for _ in [:40] do
        try
          discard <| (ax "activate").run s
          if !(← webAreaPath.run s).isEmpty then break
        catch _ => pure ()
        IO.sleep 250
      discard <| (ax "activate").run s
      IO.sleep 400
      let mut failures := 0
      for (title, program) in selected do
        try
          program.run s
          IO.println s!"PASS {title}"
          (← IO.getStdout).flush
        catch e =>
          failures := failures + 1
          IO.eprintln s!"FAIL {title}: {e}"
          try
            let outline ← shell bin #["show","--pid",s.pid,"--depth","24"]
            let clues := (outline.splitOn "\n").filter fun l => ["Address and search bar","AXHeading","click to unfollow"].any (fun needle => l.contains needle)
            IO.eprintln (String.intercalate "\n" (clues.take 8))
          catch _ => pure ()
          try (key "escape").run s catch _ => pure ()
      IO.println s!"{selected.length - failures}/{selected.length} passed"
      require (failures == 0) "Journey suite failed"
    finally
      browser.kill
      discard <| browser.wait
  finally
    server.kill
    discard <| server.wait

end Sim
