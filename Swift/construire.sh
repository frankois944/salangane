#!/bin/bash
# Compile pour Android (ARM 64 bits, Android 7 au minimum) le paquet Swift d'une app :
#   construire.sh <dossier du paquet> <nom de sa bibliothèque> <dossier de sortie>
#
# OUTILS_ANDROID dit où sont les trois outils qu'il faut :
#   swift-6.4.4-RELEASE   le Swift de swift.org, extrait du .pkg : celui de Xcode ne sait pas viser Android
#   sdk                   le SDK Swift pour Android, de la même version
#   android-ndk-r30       le NDK de Google
set -euo pipefail
paquet=$(cd "$1" && pwd) nom=$2 sortie=$3
cd "$(dirname "$0")"
outils=${OUTILS_ANDROID:?dossier des outils à indiquer, voir le début de construire.sh}
swift=$outils/swift-6.4.4-RELEASE/usr/bin/swift
export ANDROID_NDK_HOME=$outils/android-ndk-r30
for outil in "$swift" "$outils/sdk" "$ANDROID_NDK_HOME"; do
    [[ -e $outil ]] || { echo "Il manque $outil : voir le début de construire.sh" >&2; exit 1; }
done

# `@Entry` et `#Preview`, compilées pour ce Mac.
macros=$PWD/.build/macros/libEntryMacros.dylib
Macros/construire.sh "$outils/swift-6.4.4-RELEASE/usr" "$macros"

options=(--package-path "$paquet" -c release --swift-sdks-path "$outils/sdk" --swift-sdk swift-6.4.4-RELEASE_android --triple aarch64-unknown-linux-android24
    --static-swift-stdlib -Xswiftc -load-plugin-library -Xswiftc "$macros" -Xswiftc -enforce-exclusivity=unchecked)
"$swift" build "${options[@]}"
produit=$("$swift" build "${options[@]}" --show-bin-path)/lib$nom.so
mkdir -p "$sortie/arm64-v8a"
llvm=$ANDROID_NDK_HOME/toolchains/llvm/prebuilt/darwin-x86_64
"$llvm/bin/llvm-strip" --strip-unneeded -o "$sortie/arm64-v8a/lib$nom.so" "$produit"
# Swift s'appuie dessus, et Android ne la fournit pas.
cp "$llvm/sysroot/usr/lib/aarch64-linux-android/libc++_shared.so" "$sortie/arm64-v8a/"
