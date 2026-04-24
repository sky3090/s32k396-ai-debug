# S32K396 Defaults

## Repo Defaults

- Project root marker: `default.gpj`
- Preferred artifact: `bin\debug\S32K396.elf`
- Fallback artifacts: nearest `.elf` or `.hex`, then `test.hex`
- Generated Ozone project location: `.codex\ozone\<config>\<device>.jdebug`
- Generated J-Link command file location: `.codex\ozone\jlink\<config>-flash.jlink`

## Probe Defaults

- Device: `S32K396_M7_0`
- Host interface: `USB`
- Probe ID: `0`
- Target interface: `SWD`
- Speed: `4000 kHz`
- Ozone automation port: `19020`

## Override Cases

- Use `S32K396_M7_2` or another exact SEGGER device name when the target core is not M7_0.
- Set `-ProgramFile` when the current artifact is under another config directory or when a dedicated `.hex` should be flashed.
- Set `-ProbeId` when multiple J-Links are connected, or set `-HostInterface IP` and pass the J-Link IP/hostname.
- Set `-JLinkScriptFile` for board-specific attach, security unlock, or trace setup logic.

## Practical Guidance

- `Invoke-OzoneSession.ps1 -Action debug` is the normal choice for flash plus interactive debugging.
- `Invoke-OzoneSession.ps1 -Action flash` is the simplest Ozone-based flash flow.
- `Invoke-JLinkFlash.ps1` is the preferred non-GUI flash flow when `JLink.exe` is installed.
- Use `Send-OzoneCommand.ps1` only after Ozone is already open and listening on the configured port.
