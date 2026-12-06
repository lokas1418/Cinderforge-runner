# Steam and storage

Verdicts: **works** / **partial** / **blocked**. Risk: low / medium / high. No DRM bypass. Only the user's own owned content.

## 1) Downloading Steam games on-device

### Official routes

| Route | Verdict | Notes |
|---|---|---|
| Steamworks SDK as a store client | **blocked** | Steamworks is for games that talk to Steam, not for building a store/downloader. |
| Steam Web API download | **blocked** | There is no public “download this depot” Web API. `IPlayerService/GetOwnedGames` lists **names and playtime**, not files. |
| SteamPipe without any Steam protocol | **blocked** | Chunks on the CDN are encrypted. You need a **depot key** and usually a **CDN auth token** + **manifest request code**, issued only to a logged-in owner. |

### Unofficial but widely used (owner's own login)

| Tool | Licence | On iPadOS? | Verdict |
|---|---|---|---|
| SteamKit2 | LGPL-2.1 | C# / .NET. NativeAOT iOS is immature; Mono/Xamarin is a dead end for a new app. | **partial** (protocol reference, not a drop-in) |
| DepotDownloader | GPL-2.0 | Same .NET problem. Flow is the one to copy: login → depot key → manifest → HTTPS GET chunks → AES-256-CBC + zstd/LZMA/zip → write. | **partial** (spec, not binary) |
| ValvePython/steam | MIT / mixed | Python interpreter not shippable as the game runtime. | **blocked** as an in-app engine |
| CM protobuf | Valve's public `.proto` files | A Swift/C++ port (Madeira's SwiftSteam) is the realistic in-app path. | **partial** |

This repo now ships an **original Swift** implementation of that flow
(`app/CinderforgeRunner/Steam/`): IAuthenticationService, CM WebSocket
(`steamdataport`), PICS, depot keys, CDN chunks, AES + decompress,
journal under `Documents/Games/<appid>`. Madeira SwiftSteam was used as
research, **not copied** (GPL-compatible if merged later). See `docs/STEAM.md`.

**CDN shape (verified from SteamKit2):**

```
GET https://<cdn-host>/depot/<depotId>/chunk/<chunkSha1>
GET https://<cdn-host>/depot/<depotId>/manifest/<manifestId>/5
```

These **are** plain HTTPS GETs **after** the CM session has issued tokens. Headers/query may carry a CDN auth token. The body is still encrypted; decryption uses the depot key. Ownership is Steam's decision (no key ⇒ no usable files).

### Authentication on a touch device

| Method | Feasible on iPad | Notes |
|---|---|---|
| Account name + password | **works** | RSA-encrypt password via `IAuthenticationService/BeginAuthSessionViaCredentials` (Madeira SwiftSteam; SteamKit2). Never log it. |
| Steam Guard email code | **works** | `UpdateAuthSessionWithSteamGuardCode`. |
| Mobile authenticator TOTP | **works** | Same API; offer both email and app code. |
| Steam app confirmation | **partial** | Steam may push a confirm; poll `PollAuthSessionStatus`. |
| QR (`BeginAuthSessionViaQR`) | **works** | Default on Madeira's iPad sheet. Show challenge URL as QR; user scans with Steam on another device. |

DepotDownloader: `-username`/`-password`, email/2FA prompts, `-qr`, `-remember-password` (refresh token). Mirror that UX; store tokens in the **Keychain** (`kSecAttrAccessibleWhenUnlockedThisDeviceOnly`), never in `Documents`.

### ToS / ban / legality (plain language)

- Using SteamKit/DepotDownloader-style protocol to download **games the account owns** is a widespread community practice. It is **not** an official Steam client.
- The Steam Subscriber Agreement expects you to use Steam's own client. An unofficial downloader is a **ToS risk**.
- **Account-ban risk: low-to-medium**, not zero. People have used DepotDownloader for years; Valve has not run a mass ban that we can cite. Risk rises if you look like a pirate CDN, share tokens, or download depots the account does not own.
- **Legality:** downloading files you own is not the same as bypassing DRM. Do not decrypt or strip denuvo/Steam DRM, do not fetch unowned depots, do not redistribute. This is not legal advice.

### Alternative (recommended for v1 disk)

Download Windows depots on a **PC** (official Steam client or DepotDownloader with the same account) and copy the game folder to the iPad over **USB-C**, **Files SMB**, or local HTTP. **Verdict: works.** Lowest ToS drama for tomorrow morning.

## 2) iPadOS storage for a sideloaded app

| Question | Verdict |
|---|---|
| Confined to its container? | **works as designed** — yes, by default. |
| Read/write large trees outside via Files? | **partial** — `UIDocumentPicker` folder pick (iOS 13+), then `startAccessingSecurityScopedResource()`. |
| USB-C SSD | **works** — APFS/HFS+/FAT/exFAT appear in Files / the picker. |
| Persistent bookmarks | **partial** — `bookmarkData` with security scope. External-volume bookmarks are **unreliable across unplug/remount** (Apple r.102995804). Re-pick the folder if it fails. |
| `UIFileSharingEnabled` + `LSSupportsOpeningDocumentsInPlace` | **works** — exposes **Documents** in Files (the container), not the whole disk. Enabled in this app's Info.plist. |
| iCloud | **blocked for games** — size, eviction, and cost. Do not put prefixes there. |
| Per-app container size cap | **works** — **no documented byte cap** other than free space and iPadOS storage. Jetsam is RAM, not disk. |

Wine/FEX **reading through security-scoped URLs:** extra coordinator overhead, slower random reads, handles can vanish if the SSD is pulled. **Copy into the container** (or a bookmarked folder you keep alive for the session) for anything you actually play. USB is fine as the **import source**.

## 3) Storage budget on a 1 TB iPad

| Slice | Estimate |
|---|---|
| Hardware | 1 TB |
| iPadOS + system + other apps | ~50–120 GB (use 80 GB in the calculator) |
| Wine prefix + VC runtimes | ~4–12 GB |
| Shader caches (DXMT/Metal) | grows; budget 4–16 GB |
| Headroom so the device does not fill | 20 GB |
| **Left for games** | **~800–900 GB** if the iPad is otherwise empty |

Typical Windows installs (plus prefix/cache on top):

| Band | Size | How many fit (rough) |
|---|---|---|
| Indie | 1–10 GB | dozens |
| AA | 20–60 GB | about 10–30 |
| AAA | 80–150 GB+ | a handful |

`StorageBudget.ipadPro1TBEstimate` encodes this. Always check `URL.volumeAvailableCapacityForImportantUsageKey` before a download.

### Background downloads

| Mechanism | Verdict for multi-GB Steam |
|---|---|
| `URLSessionConfiguration.background` | **partial** — system owns HTTPS GETs while suspended. Queue **many** chunk URLs at once; do not start the next chunk only after waking (rate limiter). |
| `BGTaskScheduler` (`BGProcessingTask`) | **blocked** as the sole engine — minutes, opportunistic, not a 40 GB install. |
| `BGContinuedProcessingTask` (iOS 26 / iPadOS 26+) | **partial** — user-started, can run minutes+ in the background with system UI, GPU/CPU allowed. Still not a substitute for a background URLSession for the bytes. |
| App suspended | Default URLSession **stops**. Custom CM sockets **die**. |
| Steam CDN as background URLSession | **partial / works in theory** — chunks are HTTPS GETs, so they **can** be queued as background download tasks **once URLs + tokens exist**. Token expiry is the catch: a CM auth token can die while the system is still fetching. Re-auth requires the app to be running. Decrypt/decompress must run in-process when each file lands. |

**Practical recipe:** keep the app in a continued-processing task while a download runs, use a **foreground** or long-running session for CM + decrypt, and optionally hand already-authorized chunk GETs to a background URLSession. Do not pretend a 100 GB depot will finish after the user swipes the app away, unless every remaining chunk URL is already enqueued.

## Skeleton mapping

- Login UI + `SteamAuthService` / `MockSteamAuthService` + Keychain store.
- Library UI + compatibility badges + public header art.
- `DownloadManaging` / `MockDownloadManager` with pause/resume and a free-space check.
- Real CM/depot code is **not** shipped. Next: submodule Madeira's SwiftSteam or a Swift port of the IAuthenticationService + SteamKit CDN client.
