# Prerequisites

## Required

- Windows host
- SEGGER Ozone 3.38 or newer
- A reachable J-Link probe
- A target repository that can be resolved from `default.gpj`

## Optional

- SEGGER J-Link Software Pack for `JLink.exe`
- A repository-local shortcut created by `Install-ProjectShortcut.ps1`

## Expected Project Shape

- Preferred artifact: `bin\debug\S32K396.elf`
- Fallback artifacts: nearby `.elf` or `.hex`, then `test.hex`
- Default target device: `S32K396_M7_0`
- Default target interface: `SWD`
- Default speed: `4000 kHz`
- Default Ozone automation port: `19020`

## Setup Pattern

1. Install the skill into Codex.
2. Verify Ozone is new enough to support the automation socket.
3. Optionally run `scripts\Install-ProjectShortcut.ps1 -ProjectRoot <repo-root>` to create `tool\ai-debug.cmd` in the target repository.
4. Start with `tool\ai-debug.cmd dry-run` or call `Invoke-OzoneSession.ps1 -DryRun` directly.
