#!/bin/bash
# Fait entrer du Kotlin et du Java dans Swift : importer.sh <dossier du module Swift> <fichier des chemins de classes>
#
# Le module contient `swift-java.config`, la liste des classes voulues. Le Swift fabriqué va dans son dossier `Genere`.
# Les chemins (dossiers de classes et .jar) sont écrits un par ligne ; Gradle les connaît.
#
# L'outil est swift-java, de l'équipe de Swift (licence Apache 2.0). La première fois, il est téléchargé et compilé : plusieurs minutes.
set -euo pipefail
module=$(cd "$1" && pwd) chemins=$2
cd "$(dirname "$0")"
# La même version que dans le Package.swift de l'app.
version=0.7.0
outil=$PWD/.build/swift-java-$version
if [[ ! -x $outil/.build/release/swift-java ]]; then
    swift=${OUTILS_ANDROID:?dossier des outils à indiquer, voir le début de construire.sh}/swift-6.4.4-RELEASE/usr/bin/swift
    [[ -d $outil ]] || git -c advice.detachedHead=false clone --quiet --depth 1 --branch $version https://github.com/swiftlang/swift-java.git "$outil"
    "$swift" build --package-path "$outil" -c release --product swift-java
fi

# Un `--cp` par chemin : plusieurs dans le même font planter swift-java 0.7.0.
options=()
while IFS= read -r chemin; do [[ -e $chemin ]] && options+=(--cp "$chemin"); done < "$chemins"
rm -rf "$module/Genere"
mkdir -p "$module/Genere"
journal=$module/Genere/journal.txt
if ! "$outil/.build/release/swift-java" wrap-java --swift-module "$(basename "$module")" -o "$module/Genere" --config "$module/swift-java.config" "${options[@]}" \
    --depends-on SwiftJava="$outil/Sources/SwiftJava/swift-java.config" --depends-on JavaUtil="$outil/Sources/JavaStdlib/JavaUtil/swift-java.config" > "$journal" 2>&1; then
    tail -20 "$journal" >&2
    exit 1
fi
# Ce qui n'a pas pu entrer se lit dans ce journal, à côté des fichiers.
echo "$(ls "$module/Genere" | grep -c '\.swift$') classes importées, $(grep -c '^\[warning\]' "$journal" || true) fonctions laissées de côté : $journal"
