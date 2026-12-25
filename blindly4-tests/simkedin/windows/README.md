# SimKedin on Windows

Use PowerShell 7, Lean 4 via elan, Node.js, curl, and Chrome with English UI and file dialogs. Blindly4 also needs Rust and Windows build tools. Run these commands from the repository root.

```powershell
git submodule update --init --recursive
.\blindly4-tests\blindly4\windows\build.ps1
.\blindly4-tests\simkedin\windows\run.ps1 -All
```

Use `-CheckOnly` to compile without opening Chrome. Use `-Cases '1/jobs/bookmark,24/01/search-jobs'` to select cases by name. The runner accepts `BLINDLY4_BIN` and `CHROME_BIN` overrides.

The tests use a temporary Chrome profile and a local server. Keep the desktop unlocked and avoid using the keyboard during a run.

The Windows runner compiles this directory's `platform.lean` into a temporary build directory. The macOS runner compiles the parent directory's `platform.lean` instead. Both use the same `core.lean`, `preps.lean`, and `tests.lean`.
