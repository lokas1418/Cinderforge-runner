# Steam login, owned downloads, licences

## Legal note (plain language)

Downloading **games this Steam account already owns** from Valve's own
CDN is not piracy and is not a DRM bypass. Cinderforge requests depot
keys and manifests the same way GameNative / Pluvia (JavaSteam) and
DepotDownloader (SteamKit2) do: Steam only issues those keys for
**licensed** apps.

The remaining risk is **Steam's subscriber agreement**, which expects
you to use Valve's official client. An unofficial CM client is a
**ToS** matter, not a copyright one. Account-ban risk is
low-to-medium, not zero. Do not share tokens, do not fetch unowned
depots, do not strip anti-cheat or DRM. This is not legal advice.

## Licence choices (why a native Swift port)

| Option | Licence | Why we did not vendor it |
|---|---|---|
| SteamKit2 | LGPL-2.1 | C# / .NET. NativeAOT on iPadOS is not a practical host. |
| DepotDownloader | GPL-2.0 | Same .NET problem. Used as a **flow spec** only. |
| JavaSteam / GameNative / Pluvia | various | JVM. Not shippable inside this IPA. |
| Madeira SwiftSteam | GPL-3.0-or-later | Solid Swift CM stack, but it is part of a Wine/FEX tree. **Not copied.** This repo is already GPL-3.0-or-later, so a later merge is licence-compatible. |
| **This tree** | GPL-3.0-or-later | Original Swift: protobuf wire codec, IAuthenticationService HTTPS, CM WebSocket (`steamdataport`), PICS, depot keys, CDN GET, AES-256-CBC, zstd/zip/LZMA, SHA-1 / Adler-32, Keychain tokens. |

Valve's EMsg numbers and protobuf field numbers are interface facts of
the public Steam protocol (the same numbers SteamKit2 generates from
Valve `.proto` files). The implementation here is original.

## How a download works

1. **IAuthenticationService** over HTTPS  
   `GetPasswordRSAPublicKey` → RSA-PKCS1 encrypt password →
   `BeginAuthSessionViaCredentials` or `BeginAuthSessionViaQR` →
   Steam Guard email/mobile code → `PollAuthSessionStatus` →
   refresh + access JWT. Tokens go **only** in the Keychain
   (`kSecAttrAccessibleWhenUnlockedThisDeviceOnly`). Never logged.
2. **Owned list**  
   `IPlayerService/GetOwnedGames` with the access token (names,
   playtime, appids). Cover art is public CDN
   `library_600x900.jpg` / `library_hero.jpg`.
3. **CM WebSocket**  
   `ISteamDirectory/GetCMListForConnect` → `wss://…/cmsocket/` with
   subprotocol `steamdataport` → `ClientHello` + `ClientLogon` using
   the refresh token (OS type Win11 so PICS returns Windows depots).
4. **Install**  
   PICS appinfo → Windows depots → `ClientGetDepotDecryptionKey` →
   `ContentServerDirectory.GetManifestRequestCode` → CDN
   `/depot/<id>/manifest/<gid>/5/<code>` → chunk GET
   `/depot/<id>/chunk/<sha1>` → AES-256 (ECB IV + CBC body) →
   zstd / VZip / PKZip → Adler-32 → write
   `Documents/Games/<appid>/…` with a JSON resume journal.
5. **Play**  
   Find the `.exe`, require JIT (`CS_DEBUGGED` / return-42 probe),
   hand the path to `WineLaunchStub`. FEX+Wine+DXMT are **not linked**
   yet; the stub records the launch and reports that.

## What is still stubbed

- Wine / FEX / DXMT runtime (Play queues the exe only).
- LZMA VZip depends on Apple's Compression xz wrapper; some older
  depots may fail until a raw LZMA decoder is added.
- PICS access tokens for private betas.
- Background `URLSession` downloads across app death (the journal
  still lets you resume after relaunch).
- Shared redistributable depots beyond what appinfo lists as Windows.
