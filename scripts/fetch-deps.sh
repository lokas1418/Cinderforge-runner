#!/bin/sh
# Record upstreams. Do not clone huge trees in this overnight pass.
# Usage: ./scripts/fetch-deps.sh   # prints URLs only
#        ./scripts/fetch-deps.sh --init-submodules  # later, on a machine with disk

set -eu

cat <<'EOF'
Upstream (add as git submodules later; do not vendor):

  FEX-Emu     MIT           https://github.com/FEX-Emu/FEX
              Madeira fork  https://github.com/willfaust/FEX
  Wine        LGPL-2.1+     https://gitlab.winehq.org/wine/wine
              Madeira fork  https://github.com/willfaust/wine
  DXMT        MIT           https://github.com/3Shain/DXMT
              Madeira fork  https://github.com/willfaust/dxmt
  MoltenVK    Apache-2.0    https://github.com/KhronosGroup/MoltenVK
  KosmicKrisp MIT (Mesa)    https://gitlab.freedesktop.org/mesa/mesa
  Madeira     GPL-3.0+      https://github.com/willfaust/Madeira
  StikDebug   AGPL-3.0      https://github.com/StikDebug/StikDebug
  StikJIT     MPL-2.0       https://github.com/StikDebug/StikJIT
  SteamKit2   LGPL-2.1      https://github.com/SteamRE/SteamKit
  DepotDownloader GPL-2.0   https://github.com/SteamRE/DepotDownloader
  DroidDeck   (see their tree; not a base) https://github.com/Droid-Deck/DroidDeck

Madeira is the recommended product base. This skeleton stays a thin host
until those submodules are added on a Mac with Xcode.
EOF

if [ "${1:-}" = "--init-submodules" ]; then
  echo "Refusing to clone multi-gigabyte trees in the overnight environment." >&2
  echo "On a Mac: git submodule add <url> third_party/<name>" >&2
  exit 1
fi
