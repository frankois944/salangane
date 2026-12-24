#!/bin/bash
# Fabrique les binaires que Package.swift télécharge : swift-java (la bibliothèque pour Android et l'outil pour le Mac),
# et swift-syntax à la version que swift-java utilise, pour les macros de Salangane.
#
#   ./swift-java.sh                compile, et range les archives dans .build/swift-java
#   ./swift-java.sh --publish      les envoie aussi dans une release GitHub, puis met à jour Package.swift
#
#   --no-build     reprend les archives déjà faites : on publie exactement ce qu'on vient d'essayer
#   --tag <nom>    le nom de la release, si celui d'habitude est déjà pris
#
# À refaire quand swift-java, Swift ou le NDK change de version : un module Swift ne se relit qu'avec le compilateur qui l'a écrit.
# Une dizaine de minutes. Il faut JAVA_HOME, les outils Swift (outils.swift dans Exemple/local.properties, ou OUTILS_ANDROID) et, pour publier, gh.
set -euo pipefail

VERSION=0.7.0
# Les mêmes que dans SwiftTask.kt.
SWIFT=6.4.4
NDK=android-ndk-r30
TRIPLE=aarch64-unknown-linux-android24

fail() { echo "erreur : $*" >&2; exit 1; }

publish=no
builds=yes
tag="swift-java-$VERSION-swift-$SWIFT"
while [ $# -gt 0 ]; do
    case "$1" in
        --publish) publish=yes ;;
        --no-build) builds=no ;;
        --tag) [ $# -gt 1 ] || fail "--tag demande un nom"; tag="$2"; shift ;;
        *) fail "option inconnue : $1" ;;
    esac
    shift
done

root="$(cd "$(dirname "$0")" && pwd)"
cd "$root"
tools="${OUTILS_ANDROID:-$(sed -n 's/^outils\.swift=//p' Exemple/local.properties 2>/dev/null || true)}"
[ -n "$tools" ] || fail "dire où sont les outils Swift : outils.swift dans Exemple/local.properties, ou OUTILS_ANDROID"
export ANDROID_NDK_HOME="$tools/$NDK"
toolchain="$tools/swift-$SWIFT-RELEASE/usr"
llvm="$ANDROID_NDK_HOME/toolchains/llvm/prebuilt/darwin-x86_64/bin"
for needed in "$toolchain/bin/swift" "$llvm/llvm-ar" "$tools/sdk"; do [ -e "$needed" ] || fail "il manque $needed"; done

# Avant de compiler. Une release publiée ne se remplace pas : les anciens commits en attendent les mêmes fichiers.
if [ $publish = yes ]; then
    repository="$(gh repo view --json nameWithOwner --jq .nameWithOwner)"
    releases="$(gh release list --limit 1000 --json tagName --jq '.[].tagName')"
    if grep -qxF "$tag" <<< "$releases"; then fail "la release $tag existe déjà : choisir un autre nom avec --tag"; fi
fi

work="$root/.build/swift-java"
package="$work/package"
scratch="$work/scratch"
objects="$work/objects"
tool="$work/SwiftJavaTool.artifactbundle"
library="$work/SwiftJavaAndroid.artifactbundle"
syntax="$work/SwiftSyntaxMac.artifactbundle"
bundles=("$tool" "$library" "$syntax")
made="$work/versions.txt"
versions="swift-java $VERSION, Swift $SWIFT, $NDK, $TRIPLE"

# Masque le dossier personnel, à longueur égale : plus court, tout le fichier serait décalé.
hide_home() { LC_ALL=C perl -0777 -pi -e 's/\Q$ENV{HOME}\E/"x" x length($ENV{HOME})/ge' "$@"; }

# Copie un programme sans ses symboles, ni les dossiers de cette machine où il chercherait ses bibliothèques.
copy_program() {
    local copy="$2/$(basename "$1")"
    cp "$1" "$copy"
    strip -S -x "$copy"
    otool -l "$copy" | sed -n 's/^ *path \(.*\) (offset.*/\1/p' | sort -u | while read -r path; do
        case "$path" in /usr/lib/swift|@*) ;; *) install_name_tool -delete_rpath "$path" "$copy" ;; esac
    done
    # Des messages d'erreur citent encore le fichier d'où ils viennent (#filePath).
    hide_home "$copy"
    # Modifié, il n'a plus de signature valable, et macOS refuserait de l'ouvrir.
    codesign --force --sign - "$copy"
}

make_binaries() {
    rm -rf "$made" "$objects" "${bundles[@]}" "${bundles[@]/%/.zip}"
    mkdir -p "$package/Sources/Tout" "$tool" "$library/include" "$syntax/include" "$objects"

    # Un paquet vide qui dépend de swift-java : SwiftPM ne compile pour Android que ce dont une cible a besoin.
    cat > "$package/Package.swift" <<EOF
// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "Tout",
    platforms: [.macOS(.v15)],
    dependencies: [.package(url: "https://github.com/swiftlang/swift-java", exact: "$VERSION")],
    targets: [.target(name: "Tout", dependencies: [.product(name: "SwiftJavaStatic", package: "swift-java"), .product(name: "JavaUtil", package: "swift-java")])]
)
EOF
    echo "// Rien." > "$package/Sources/Tout/Tout.swift"

    # Un module garde les options du compilateur, avec les dossiers de cette machine : rien de cela ne doit être publié.
    build=("$toolchain/bin/swift" build --package-path "$package" --scratch-path "$scratch" -c release -debug-info-format none
        -Xswiftc -no-serialize-debugging-options -Xswiftc -file-prefix-map -Xswiftc "$scratch=.")
    for_android=(--swift-sdks-path "$tools/sdk" --swift-sdk "swift-$SWIFT-RELEASE_android" --triple "$TRIPLE" --static-swift-stdlib -Xswiftc -enforce-exclusivity=unchecked)
    echo "Compilation de l'outil pour le Mac…"
    "${build[@]}" --product swift-java
    mac="$("${build[@]}" --product swift-java --show-bin-path)"
    echo "Compilation de la bibliothèque pour Android…"
    "${build[@]}" "${for_android[@]}"
    android="$("${build[@]}" "${for_android[@]}" --show-bin-path)"
    sources="$scratch/checkouts/swift-java"
    headers="$scratch/checkouts/swift-java-jni-core/Sources/CSwiftJavaJNI/include"

    # L'outil qui écrit le Swift, et ce que swift-java sait déjà traduire, qu'il relit à chaque import.
    copy_program "$mac/swift-java" "$tool"
    # Absente des macOS d'avant 26.
    cp "$toolchain/lib/swift-6.2/macosx/libswiftCompatibilitySpan.dylib" "$tool"
    cp "$sources/Sources/SwiftJava/swift-java.config" "$tool/SwiftJava.config"
    cp "$sources/Sources/JavaStdlib/JavaUtil/swift-java.config" "$tool/JavaUtil.config"
    cat > "$tool/info.json" <<EOF
{ "schemaVersion": "1.0", "artifacts": { "swift-java": { "type": "executable", "version": "$VERSION",
  "variants": [{ "path": "swift-java", "supportedTriples": ["arm64-apple-macosx"] }] } } }
EOF

    # Les bibliothèques d'Android, leurs modules et la macro. SwiftPM ne connaît que les en-têtes C : Gradle montre le reste au compilateur.
    modules=(SwiftJavaJNICore SwiftJava SwiftJavaRuntimeSupport JavaUtil)
    # JNI_OnLoad devient privée : d'une archive, elle ne sortirait pas de l'app, et Java ne la verrait pas. SalanganeKotlin offre la sienne (Chargement.swift).
    for name in "${modules[@]}" CSwiftJavaJNI; do "$llvm/llvm-objcopy" --strip-debug --localize-symbol=JNI_OnLoad "$android/$name.o" "$objects/$name.o"; done
    for name in "${modules[@]}"; do cp -R "$android/$name.swiftmodule" "$library/include"; done
    cp "$headers/CSwiftJavaJNI.h" "$headers/module.modulemap" "$library/include"
    "$llvm/llvm-ar" rcsD "$library/libSwiftJava.a" "$objects"/*.o
    copy_program "$mac/SwiftJavaMacros" "$library"
    cat > "$library/info.json" <<EOF
{ "schemaVersion": "1.0", "artifacts": { "SwiftJavaAndroid": { "type": "staticLibrary", "version": "$VERSION",
  "variants": [{ "path": "libSwiftJava.a", "supportedTriples": ["$TRIPLE"],
    "staticLibraryMetadata": { "headerPaths": ["include"], "moduleMapPath": "include/module.modulemap" } }] } } }
EOF

    # swift-syntax, à la version que SwiftPM a choisie pour swift-java. Les macros de Salangane s'y relient, sur le Mac.
    syntax_version="$(perl -0777 -ne 'print $1 if /"identity" : "swift-syntax".*?"version" : "([^"]+)"/s' "$package/Package.resolved")"
    [ -n "$syntax_version" ] || fail "version de swift-syntax introuvable"
    syntax_modules=(SwiftBasicFormat SwiftCompilerPlugin SwiftCompilerPluginMessageHandling SwiftDiagnostics SwiftIfConfig SwiftLexicalLookup SwiftOperators SwiftParser SwiftParserDiagnostics
        SwiftSyntax SwiftSyntaxBuilder SwiftSyntaxMacroExpansion SwiftSyntaxMacros SwiftSyntax509 SwiftSyntax510 SwiftSyntax600 SwiftSyntax601 SwiftSyntax602 SwiftSyntax603)
    syntax_objects=("$mac/_SwiftSyntaxCShims.o")
    for name in "${syntax_modules[@]}"; do
        # Le Mac Intel n'est pas pris en charge : ses modules doubleraient la taille.
        mkdir "$syntax/include/$name.swiftmodule"
        cp "$mac/$name.swiftmodule"/arm64-apple-macos.swift{module,doc} "$syntax/include/$name.swiftmodule"
        # Ils citent les modules du Mac dont ils ont eu besoin. Le compilateur n'y revient pas.
        hide_home "$syntax/include/$name.swiftmodule"/*
        syntax_objects+=("$mac/$name.o")
    done
    cp "$scratch/checkouts/swift-syntax/Sources/_SwiftSyntaxCShims/include/"* "$syntax/include"
    libtool -static -D -arch_only arm64 -no_warning_for_no_symbols -o "$syntax/libSwiftSyntax.a" "${syntax_objects[@]}"
    cat > "$syntax/info.json" <<EOF
{ "schemaVersion": "1.0", "artifacts": { "SwiftSyntaxMac": { "type": "staticLibrary", "version": "$syntax_version",
  "variants": [{ "path": "libSwiftSyntax.a", "supportedTriples": ["arm64-apple-macosx"],
    "staticLibraryMetadata": { "headerPaths": ["include"], "moduleMapPath": "include/module.modulemap" } }] } } }
EOF

    # La licence Apache accompagne ce qu'on redistribue.
    cp "$sources/LICENSE.txt" "$tool"
    cp "$sources/LICENSE.txt" "$library"
    cp "$scratch/checkouts/swift-syntax/LICENSE.txt" "$syntax"
    for bundle in "${bundles[@]}"; do
        chmod -R u+w "$bundle"
        # Ces archives sont publiques : mieux vaut échouer que d'y laisser le nom de quelqu'un.
        if grep -rlF "$HOME" "$bundle"; then fail "un chemin personnel est resté dans ces fichiers"; fi
        ditto -c -k --norsrc --noextattr --keepParent "$bundle" "$bundle.zip"
        echo "$bundle.zip : $(swift package compute-checksum "$bundle.zip")"
    done
    echo "$versions" > "$made"
}

if [ $builds = yes ]; then make_binaries
elif [ "$(cat "$made" 2>/dev/null)" != "$versions" ]; then fail "pas d'archives pour ces versions : relancer sans --no-build"
fi
[ $publish = yes ] || exit 0

# Pas « latest » : cette place est pour les versions de Salangane.
gh release create "$tag" --latest=false --title "swift-java $VERSION, Swift $SWIFT" \
    --notes "Prebuilt [swift-java](https://github.com/swiftlang/swift-java) $VERSION (Apache 2.0), downloaded by SwiftPM from \`Package.swift\`. Android arm64 library and Apple silicon Mac tool, with the [swift-syntax](https://github.com/swiftlang/swift-syntax) version it uses. For Swift $SWIFT only." \
    "${bundles[@]/%/.zip}"
for bundle in "${bundles[@]}"; do
    file="$(basename "$bundle.zip")"
    export NAME="${file%%.*}" URL="https://github.com/$repository/releases/download/$tag/$file" CHECKSUM="$(swift package compute-checksum "$bundle.zip")"
    perl -0777 -pi -e '
        my $new = ".binaryTarget(name: \"$ENV{NAME}\", url: \"$ENV{URL}\", checksum: \"$ENV{CHECKSUM}\")";
        s/\.binaryTarget\(name: "\Q$ENV{NAME}\E", [^)]*\)/$new/ == 1 or die "Package.swift : cible $ENV{NAME} introuvable\n"' Package.swift
done
echo "Release $tag publiée, Package.swift mis à jour."
