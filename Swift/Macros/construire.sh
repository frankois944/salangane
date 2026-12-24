#!/bin/bash
# Compile pour ce Mac les deux petites macros dont les écrans ont besoin : construire.sh <dossier usr de Swift> <sortie>
set -euo pipefail
cd "$(dirname "$0")"
[[ $2 -nt Entry.swift ]] && exit 0
mkdir -p "$(dirname "$2")"
"$1/bin/swiftc" -O -emit-library -module-name EntryMacros -o "$2" Entry.swift -sdk "$(xcrun --show-sdk-path)" -suppress-warnings \
    -I "$1/lib/swift/host" -L "$1/lib/swift/host" -lSwiftSyntax -lSwiftSyntaxMacros -Xlinker -rpath -Xlinker "$1/lib/swift/host"
