---
name: s32k396-ai-debug
description: Automate Windows debug workflows for NXP S32K396 projects that use SEGGER J-Link and Ozone. Use when Codex needs to locate the current ELF or HEX, generate or refresh an Ozone project, start or attach a debug session, send Ozone automation commands, capture HardFault and register state, save text snapshots, or install a project-local `tool\ai-debug.cmd` shortcut so the workflow can be reused in other repositories.
---

# S32K396 AI Debug

Use the bundled PowerShell scripts to drive S32K396 debug sessions instead of recreating Ozone and J-Link commands each time.

## Quick Start

If the skill is installed into Codex, Codex can call the scripts directly from `scripts/`.

If the repository owner wants a project-local shortcut command, install it once:

```powershell
powershell -ExecutionPolicy Bypass -File <skill-path>\scripts\Install-ProjectShortcut.ps1 -ProjectRoot <repo-root>
```

That creates `tool\ai-debug.cmd` inside the target repository.

Typical project commands after installation:

```bat
tool\ai-debug.cmd debug
tool\ai-debug.cmd status
tool\ai-debug.cmd fault
tool\ai-debug.cmd stack -StackWords 32
tool\ai-debug.cmd snapshot
```

## Workflow

1. Resolve the repository root by walking upward until `default.gpj` is found.
2. Resolve the program artifact. Prefer `bin\debug\S32K396.elf`, then nearby `.elf` or `.hex` files, then `test.hex`.
3. Regenerate the `.jdebug` project under `.codex\ozone\...` so the current artifact and probe settings are encoded in the project.
4. Start Ozone with the automation socket port.
5. Use `debug`, `flash`, `attach`, `attach-halt`, `halt`, `reset`, and `go` to control execution.
6. Use `regs`, `fault`, `stack`, and `snapshot` to collect analysis data after a crash.
7. Use `jlink-flash` only when `JLink.exe` is installed and a GUI-less flash flow is preferred.

## Script Map

- `scripts/Invoke-OzoneSession.ps1`
  Main entry point for `debug`, `flash`, `open`, `attach`, and `attach-halt`.
- `scripts/Send-OzoneCommand.ps1`
  Sends raw Ozone automation commands to an already-running session.
- `scripts/Capture-OzoneState.ps1`
  Captures register, fault, stack, and snapshot data in text form.
- `scripts/Invoke-JLinkFlash.ps1`
  Uses `JLink.exe` in batch mode to flash the current artifact without Ozone.
- `scripts/Install-ProjectShortcut.ps1`
  Installs `tool\ai-debug.cmd` into a target repository so users can run the workflow with short commands.
- `scripts/_common.ps1`
  Shared path resolution, project generation, socket IO, and tool discovery helpers.

## Defaults

Read [s32k396-defaults.md](references/s32k396-defaults.md) only when the target project differs from the validated defaults.

Read [prerequisites.md](references/prerequisites.md) when setting up the skill on a new machine or when Ozone automation does not connect.

## Practical Notes

- Prefer Ozone `3.38+`. Older versions may open the GUI but not expose the automation socket.
- Treat `S32K396_M7_0` as the safe default core unless the user explicitly targets another core.
- For attach flows on running systems, prefer `attach-halt` first if plain `attach` is unstable.
- For HardFault analysis, run `fault` and `snapshot` after the program halts. The text snapshot is easier for Codex to analyze than GUI-only state.
- Override `-StartupSymbol`, `-ProgramFile`, `-Device`, `-ProbeId`, `-Port`, or `-JLinkScriptFile` when the target project needs different connect logic.
