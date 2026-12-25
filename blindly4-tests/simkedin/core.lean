import Lean
open Lean System

namespace Sim

structure Session where
  bin : String
  pid : String
  base : String
  dir : FilePath
abbrev Journey := ReaderT Session IO
abbrev Test := String × Journey Unit

def require (ok : Bool) (message : String) : IO Unit :=
  unless ok do throw <| IO.userError message

def shell (cmd : String) (args : Array String) : IO String := do
  let o ← IO.Process.output {cmd, args}
  require (o.exitCode == 0) s!"{cmd} {args}: {o.stderr} {o.stdout.take 350}"
  return o.stdout

def ax (cmd : String) (args : Array String := #[]) : Journey Json := do
  let s ← read
  let msg ← shell s.bin (#[cmd, "--pid", s.pid] ++ args)
  IO.ofExcept (Json.parse msg)

def key (k : String) : Journey Unit := do
  discard <| ax "key" #["--key",k]
  IO.sleep 75

def field (n : Json) (k : String) := (n.getObjValAs? String k).toOption.getD ""

structure Hit where
  path : String
  node : Json
  deriving Inhabited

partial def scan (n : Json) (p : String) (web : Bool)
    (accept : Json → Bool) : Array Hit := Id.run do
  let inside := web || field n "role" == "AXWebArea"
  let mut hits := if inside && accept n then #[⟨p,n⟩] else #[]
  for (c,i) in ((n.getObjValAs? (Array Json) "children").toOption.getD #[]).zipIdx do
    hits := hits ++ scan c (if p.isEmpty then toString i else s!"{p}.{i}") inside accept
  return hits

def readTree (normalize : String) : Journey Json := do
  let s ← read
  -- Discard per-node attribute catalogs before interpreting the AX tree in Lean.
  -- Preserve every child and its index, including unnamed layout groups.
  let compact := r#"
    const [binary, pid, base, normalize] = process.argv.slice(1);
    const args = ['tree', '--pid', pid, '--depth', '56', '--max-nodes', '10000'];
    const raw = require('node:child_process').execFileSync(binary, args, {maxBuffer: 128 * 1024 * 1024});
    const reply = JSON.parse(raw);
    if (reply.truncated) throw Error('Incomplete AX tree');
    if (normalize) require(normalize)(reply.tree, base);
    process.stdout.write(JSON.stringify(reply.tree, ['role','title','description','value','children']));
  "#
  IO.ofExcept <| Json.parse (← shell "node" #["-e",compact,s.bin,s.pid,s.base,normalize])

def named (n : Json) (label : String) :=
  ["title","description","value"].any fun k => field n k == label

def locateIn (tree : Journey Json) (description : String) (accept : Json → Bool) : Journey Hit := do
  for _ in [:5] do
    let hits := scan (← tree) "" false accept
    if let some hit := hits[0]? then return hit
    IO.sleep 150
  throw <| IO.userError s!"AX control or evidence missing: {description}"

def nativeMatches (role : String) (depth : Nat) : Journey (Array Json) := do
  let reply ← ax "find" #["--role",role,"--limit","10","--depth",toString depth]
  return (reply.getObjValAs? (Array Json) "matches").toOption.getD #[]

end Sim
