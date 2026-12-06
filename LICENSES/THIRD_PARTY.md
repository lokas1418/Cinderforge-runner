# Third-party licences

Original Cinderforge Runner sources: **GPL-3.0-or-later** (`LICENSE`).
No huge upstream trees are vendored. URLs: `scripts/fetch-deps.sh`.

| Component | Licence | How we use it overnight |
|---|---|---|
| Madeira | GPL-3.0-or-later + Metal Shader Converter exception | Research; recommended future base. Not copied. |
| FEX-Emu | MIT (upstream); Madeira patches GPL | Not vendored |
| Wine | LGPL-2.1-or-later | Not vendored. LGPL remains compatible with our GPL-3. |
| DXMT | MIT (upstream); Madeira patches GPL | Not vendored |
| MoltenVK | Apache-2.0 | Documented; not linked |
| KosmicKrisp (Mesa) | MIT | Documented; macOS-only today; not linked |
| StikDebug | AGPL-3.0 | Protocol + URL scheme documented. Our script is original. Opening their app via URL is not a combined work of their source. |
| StikJIT | MPL-2.0 | INTEGRATION.md protocol implemented in our C + JS |
| SteamKit2 | LGPL-2.1 | Protocol reference only; **not vendored**. Native Swift port of the needed pieces lives under `app/CinderforgeRunner/Steam/`. |
| DepotDownloader | GPL-2.0 | Flow documented; not vendored |
| JavaSteam / GameNative | various | Research only; JVM not shipped |
| DroidDeck | their tree (mixed; often GPL for drivers) | Research only; not a base |
| Apple Metal / iPadOS SDK | Apple SDK terms | Headers only when compiled on a Mac |
| Apple Game Porting Toolkit / D3DMetal | Proprietary GPTK agreement (non-commercial redistribution of the framework; Mac evaluation) | **Not bundled** |
| Apple Metal Shader Converter | Apple terms; Madeira has a GPL exception for linking | **Not bundled** |
| Steam brand / protocol | Valve | We do not ship Valve binaries. Login/download would use the user's account for owned content only. |

If this project later **statically links** Madeira/Wine/FEX, keep GPL-3.0-or-later, ship corresponding source, and preserve LGPL for Wine object files if dynamically linked.

Do not add Apple D3DMetal to an IPA.
