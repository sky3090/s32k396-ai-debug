# s32k396-ai-debug

Automate `NXP S32K396 + SEGGER J-Link + Ozone` debug workflows for Codex / ChatGPT Codex on Windows.

This skill helps Codex:

- find the current `ELF` / `HEX`
- generate or refresh an Ozone `.jdebug` project
- launch Ozone and control the session
- attach / halt / reset / continue
- capture registers, fault state, stack data, and text snapshots
- install a project-local `tool\ai-debug.cmd` shortcut for reuse

## Requirements

- Windows
- SEGGER Ozone `3.38+`
- SEGGER J-Link probe
- Target project root contains `default.gpj`

Optional:

- SEGGER J-Link Software Pack
  Required only for `JLink.exe` command-line flashing

## Install The Skill

Copy the whole folder:

`s32k396-ai-debug`

to your local Codex skills directory, for example:

`C:\Users\<your-user>\.codex\skills\s32k396-ai-debug`

## Install The Project Shortcut

If you want short commands inside a target project, run:

```powershell
powershell -ExecutionPolicy Bypass -File C:\Users\<your-user>\.codex\skills\s32k396-ai-debug\scripts\Install-ProjectShortcut.ps1 -ProjectRoot D:\work\MyProject
```

This creates:

`tool\ai-debug.cmd`

inside the target project.

After that, run commands from the project root such as:

```bat
tool\ai-debug.cmd dry-run
tool\ai-debug.cmd debug
tool\ai-debug.cmd status
tool\ai-debug.cmd fault
tool\ai-debug.cmd stack
tool\ai-debug.cmd snapshot
```

## Common Commands

### Start Ozone And Debug

```bat
tool\ai-debug.cmd debug
```

### Flash Only

```bat
tool\ai-debug.cmd flash
```

### Attach To A Running Target

```bat
tool\ai-debug.cmd attach
tool\ai-debug.cmd attach-halt
```

### Debug Control

```bat
tool\ai-debug.cmd halt
tool\ai-debug.cmd reset
tool\ai-debug.cmd go
```

### Collect Crash Data

```bat
tool\ai-debug.cmd regs
tool\ai-debug.cmd fault
tool\ai-debug.cmd stack
tool\ai-debug.cmd snapshot
```

### Command-Line J-Link Flash

```bat
tool\ai-debug.cmd jlink-flash
```

This requires `JLink.exe`.

## Default Assumptions

Unless overridden, the skill uses:

- device: `S32K396_M7_0`
- interface: `SWD`
- speed: `4000 kHz`
- automation port: `19020`
- startup symbol: `main_core0`
- preferred artifact: `bin\debug\S32K396.elf`

## Useful Overrides

### Select Another Core

```bat
tool\ai-debug.cmd debug -Device S32K396_M7_2
```

### Select A Specific Probe

```bat
tool\ai-debug.cmd debug -ProbeId 123456789
```

### Change Startup Symbol

```bat
tool\ai-debug.cmd debug -StartupSymbol _core_loop
```

### Use Another Program File

```bat
tool\ai-debug.cmd debug -ProgramFile D:\work\MyProject\bin\release\app.elf
```

## Output Artifacts

`snapshot` saves text-friendly debug artifacts under:

`.codex\debug-sessions\<timestamp>\`

Typical files include:

- `summary.json`
- `core-registers.json`
- `core-registers.txt`
- `fault-registers.json`
- `fault-registers.txt`
- `stack.json`
- `stack.txt`
- `ozone-raw.log`

These files are meant to be shared with Codex for fault analysis.

## Repository Layout

```text
s32k396-ai-debug/
  agents/
  references/
  scripts/
  SKILL.md
  使用说明.txt
```

## Troubleshooting

### Ozone Is Open But `OzoneRunning` Is `False`

Typical causes:

- Ozone version is too old
- Ozone was not started through the skill
- the Ozone automation socket is not listening

Use Ozone `3.38+`, then start it with:

```bat
tool\ai-debug.cmd debug
```

### Ozone Shows `Symbol main is unknown`

This usually means the project does not use a regular `main()`.

This skill defaults to:

`main_core0`

Override it when needed:

```bat
tool\ai-debug.cmd debug -StartupSymbol <your-entry-symbol>
```

### `jlink-flash` Does Not Work

Install the SEGGER J-Link Software Pack so `JLink.exe` is available.

## Notes

- Prefer `fault` plus `snapshot` after a crash. The text artifacts are easier for Codex to analyze than GUI-only state.
- If plain `attach` is unstable on a running system, use `attach-halt` first.
- This repository is aimed at sharing the skill folder. The actual target project remains separate.
