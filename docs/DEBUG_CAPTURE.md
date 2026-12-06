# Debug capture

Approach: **in-process session logs + MetricKit + a last-session marker +
a share-sheet zip**. Nothing leaves the device unless the user taps
**Export debug bundle**. Steam tokens, passwords, Guard codes, and
account names are stripped or never written.

## What is in a session

| Stream | Where | Default |
|---|---|---|
| Wine | `Caches/Logs/<session>/wine.log` | `WINEDEBUG=+timestamp,err+all,fixme-all,warn-all` |
| FEX | `…/fex.log` | `FEX_OUTPUTLOG` |
| DXMT / Metal | `…/dxmt.log` | errors + validation when the profile enables strict |
| JIT | `…/jit.log` | CS_DEBUGGED, probe result |
| Session | `…/session.log` | boot, play, backend |
| FPS / frame time / memory / thermal | `…/performance.json` | 1 Hz samples: `CACurrentMediaTime` dt, `os_proc_available_memory`, `ProcessInfo.thermalState` |
| MetricKit | `Caches/Logs/metrickit/` | crash and hang `MXDiagnosticPayload` JSON |
| Last session | `Application Support/last-session.json` | `endedCleanly=false` at launch; set true on background |

If the next launch finds `endedCleanly=false`, Diagnostics shows
**Last session crashed**.

## Export

One tap builds a zip via `NSFileCoordinator` `.forUploading` and opens
the iPadOS share sheet. Contents: `device.json` (model, OS, GPU family,
working set, thermal, JIT, last appid/backend, WINEDEBUG), copied logs,
MetricKit payloads, performance samples, last-session marker.

`device.json` explicitly notes that **no Steam tokens or passwords**
are included. Log lines containing `password`, `refresh_token`,
`access_token`, `guard`, or `steamid` are replaced with `<redacted>`.

## Why this, not a debugger daemon

iPadOS will not let a sideloaded app attach to itself without the
StikDebug JIT path. MetricKit is the supported crash/hang channel.
A folder of text logs plus a zip is what you can actually AirDrop
after a jetsam or a Wine abort.
