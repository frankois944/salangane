#!/bin/bash
# Makes the binaries that Package.swift downloads: swift-java (the library for Android and the tool for the Mac),
# and swift-syntax at the version swift-java uses, for Salangane's macros.
#
#   ./swift-java.sh                builds, and puts the archives in .build/swift-java
#   ./swift-java.sh --publish      also sends them to a GitHub release, then updates Package.swift
#
#   --version <x>  the version of swift-java; by default, the latest one published
#   --no-build     reuses the archives already made: what gets published is exactly what was just tried
#   --tag <name>   the name of the release, if the usual one is taken
#
# To run again when swift-java, Swift or the NDK changes version: a Swift module can only be read by the compiler that wrote it.
# About ten minutes. Needs JAVA_HOME, the Swift tools (the setup command, in Example, says where they are looked for) and, to publish, gh.
set -euo pipefail

# The same as in SwiftTask.kt.
TRIPLE=aarch64-unknown-linux-android24

fail() { echo "error: $*" >&2; exit 1; }

publish=no
builds=yes
version=
tag=
while [ $# -gt 0 ]; do
    case "$1" in
        --publish) publish=yes ;;
        --no-build) builds=no ;;
        --version) [ $# -gt 1 ] || fail "--version needs a number"; version="$2"; shift ;;
        --tag) [ $# -gt 1 ] || fail "--tag needs a name"; tag="$2"; shift ;;
        *) fail "unknown option: $1" ;;
    esac
    shift
done

root="$(cd "$(dirname "$0")" && pwd)"
cd "$root"
# The versions every other command uses.
needs() { /usr/bin/plutil -extract "$1.version" raw -o - Plugin/dependencies.json; }
SWIFT="$(needs swift)"
NDK="$(needs ndk)"
IFS=: read -r -a chosen <<< "${SWIFT_ANDROID_TOOLS:-}:$(sed -n 's/^swift\.tools=//p' Example/AndroidApp/local.properties 2>/dev/null || true)"
android="$(sed -n 's/^sdk\.dir=//p' Example/AndroidApp/local.properties 2>/dev/null || true)"
android="${android:-${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}}"
# The same places as in Dependencies.swift, in the same order.
swiftly="${SWIFTLY_TOOLCHAINS_DIR:-$HOME/Library/Developer/Toolchains}"
toolchain="" sdks="" ndk=""
for folder in "$swiftly" "${chosen[@]}"; do for name in "swift-$SWIFT-RELEASE.xctoolchain" "swift-$SWIFT-RELEASE"; do
    if [ -z "$toolchain" ] && [ -n "$folder" ] && [ -e "$folder/$name/usr/bin/swift" ]; then toolchain="$folder/$name/usr"; fi
done; done
[ -n "$toolchain" ] || fail "Swift $SWIFT of swift.org was not found"
for folder in "$swiftly" "$HOME/Library/org.swift.swiftpm/swift-sdks" "${chosen[@]}" "${chosen[@]/%//sdk}"; do
    if [ -z "$sdks" ] && [ -e "$folder/swift-$(needs swiftSDK)-RELEASE_android.artifactbundle/swift-android/swift-sdk.json" ]; then sdks="$folder"; fi
done
[ -n "$sdks" ] || fail "the Swift SDK for Android was not found"
for folder in "${ANDROID_NDK_HOME:-}" "${ANDROID_NDK_ROOT:-}" "$android"/ndk/* "${chosen[@]/%//android-ndk-$NDK}"; do
    if [ -d "$folder/toolchains/llvm/prebuilt/darwin-x86_64" ] && grep -qx "Pkg.ReleaseName = $NDK" "$folder/source.properties" 2>/dev/null; then ndk="$folder"; break; fi
done
[ -n "$ndk" ] || fail "the Android NDK $NDK was not found"
# SwiftPM reads the second one first.
export ANDROID_NDK_HOME="$ndk" ANDROID_NDK_ROOT="$ndk"
llvm="$ANDROID_NDK_HOME/toolchains/llvm/prebuilt/darwin-x86_64/bin"

work="$root/.build/swift-java"
made="$work/versions.txt"
if [ $builds = no ]; then
    # The version of what was built, even if a newer one came out since.
    [ -f "$made" ] || fail "no archives yet: run again without --no-build"
    built="$(sed -n 's/^swift-java //p' "$made")"
    [ -z "$version" ] || [ "$version" = "$built" ] || fail "the archives are for swift-java $built: run again without --no-build"
    version="$built"
elif [ -z "$version" ]; then
    # Only finished versions: no "-beta" nor "-rc".
    version="$(git ls-remote --tags --refs https://github.com/swiftlang/swift-java | sed 's#.*/##' | grep -E '^[0-9]+\.[0-9]+\.[0-9]+$' | sort -V | tail -1)"
    [ -n "$version" ] || fail "latest version of swift-java not found"
fi
[ -n "$tag" ] || tag="swift-java-$version-swift-$SWIFT"
echo "swift-java $version, Swift $SWIFT"

# Before building. A published release is never replaced: older commits expect the same files from it.
if [ $publish = yes ]; then
    repository="$(gh repo view --json nameWithOwner --jq .nameWithOwner)"
    releases="$(gh release list --limit 1000 --json tagName --jq '.[].tagName')"
    if grep -qxF "$tag" <<< "$releases"; then fail "release $tag already exists: choose another name with --tag"; fi
fi

package="$work/package"
scratch="$work/scratch"
objects="$work/objects"
tool="$work/SwiftJavaTool.artifactbundle"
library="$work/SwiftJavaAndroid.artifactbundle"
syntax="$work/SwiftSyntaxMac.artifactbundle"
bundles=("$tool" "$library" "$syntax")
versions="swift-java $version
Swift $SWIFT, $NDK, $TRIPLE"

# Masks the home folder, at equal length: any shorter, the whole file would shift.
hide_home() { LC_ALL=C perl -0777 -pi -e 's/\Q$ENV{HOME}\E/"x" x length($ENV{HOME})/ge' "$@"; }

# Copies a program without its symbols, nor the folders of this machine where it would look for its libraries.
copy_program() {
    local copy="$2/$(basename "$1")"
    cp "$1" "$copy"
    strip -S -x "$copy"
    otool -l "$copy" | sed -n 's/^ *path \(.*\) (offset.*/\1/p' | sort -u | while read -r path; do
        case "$path" in /usr/lib/swift|@*) ;; *) install_name_tool -delete_rpath "$path" "$copy" ;; esac
    done
    # Error messages still name the file they come from (#filePath).
    hide_home "$copy"
    # Once modified, its signature is no longer valid, and macOS would refuse to open it.
    codesign --force --sign - "$copy"
}

make_binaries() {
    rm -rf "$made" "$objects" "${bundles[@]}" "${bundles[@]/%/.zip}"
    mkdir -p "$package/Sources/All" "$tool" "$library/include" "$syntax/include" "$objects"

    # An empty package that depends on swift-java: for Android, SwiftPM only builds what a target needs.
    cat > "$package/Package.swift" <<EOF
// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "All",
    platforms: [.macOS(.v15)],
    dependencies: [.package(url: "https://github.com/swiftlang/swift-java", exact: "$version")],
    targets: [.target(name: "All", dependencies: [.product(name: "SwiftJavaStatic", package: "swift-java"), .product(name: "JavaUtil", package: "swift-java")])]
)
EOF
    echo "// Nothing." > "$package/Sources/All/All.swift"

    # A module keeps the compiler's options, with the folders of this machine: none of that may be published.
    build=("$toolchain/bin/swift" build --package-path "$package" --scratch-path "$scratch" -c release -debug-info-format none
        -Xswiftc -no-serialize-debugging-options -Xswiftc -file-prefix-map -Xswiftc "$scratch=.")
    for_android=(--swift-sdks-path "$sdks" --swift-sdk "swift-$SWIFT-RELEASE_android" --triple "$TRIPLE" --static-swift-stdlib -Xswiftc -enforce-exclusivity=unchecked)
    echo "Building the tool for the Mac…"
    "${build[@]}" --product swift-java
    mac="$("${build[@]}" --product swift-java --show-bin-path)"
    echo "Building the library for Android…"
    "${build[@]}" "${for_android[@]}"
    android="$("${build[@]}" "${for_android[@]}" --show-bin-path)"
    sources="$scratch/checkouts/swift-java"
    headers="$scratch/checkouts/swift-java-jni-core/Sources/CSwiftJavaJNI/include"

    # The tool that writes the Swift, and what swift-java can already translate, which it reads again on every import.
    copy_program "$mac/swift-java" "$tool"
    # Missing from macOS before 26.
    cp "$toolchain/lib/swift-6.2/macosx/libswiftCompatibilitySpan.dylib" "$tool"
    cp "$sources/Sources/SwiftJava/swift-java.config" "$tool/SwiftJava.config"
    cp "$sources/Sources/JavaStdlib/JavaUtil/swift-java.config" "$tool/JavaUtil.config"
    cat > "$tool/info.json" <<EOF
{ "schemaVersion": "1.0", "artifacts": { "swift-java": { "type": "executable", "version": "$version",
  "variants": [{ "path": "swift-java", "supportedTriples": ["arm64-apple-macosx"] }] } } }
EOF

    # The libraries for Android, their modules and the macro. SwiftPM only knows C headers: Gradle shows the rest to the compiler.
    modules=(SwiftJavaJNICore SwiftJava SwiftJavaRuntimeSupport JavaUtil)
    # JNI_OnLoad becomes private: from an archive, it would not leave the app, and Java would not see it. SalanganeKotlin provides its own (Loading.swift).
    for name in "${modules[@]}" CSwiftJavaJNI; do "$llvm/llvm-objcopy" --strip-debug --localize-symbol=JNI_OnLoad "$android/$name.o" "$objects/$name.o"; done
    for name in "${modules[@]}"; do cp -R "$android/$name.swiftmodule" "$library/include"; done
    cp "$headers/CSwiftJavaJNI.h" "$headers/module.modulemap" "$library/include"
    # Their Swift too: only the compiler of Xcode writes modules its editor can read, so every Mac builds those itself (PrepareXcode.kt).
    for name in SwiftJavaJNICore SwiftJava JavaUtil; do
        case $name in
            SwiftJavaJNICore) from="$scratch/checkouts/swift-java-jni-core/Sources/$name" ;;
            JavaUtil) from="$sources/Sources/JavaStdlib/$name" ;;
            *) from="$sources/Sources/$name" ;;
        esac
        mkdir -p "$library/Sources/$name"
        rsync -a --prune-empty-dirs --include='*/' --include='*.swift' --exclude='*' "$from/" "$library/Sources/$name/"
    done
    "$llvm/llvm-ar" rcsD "$library/libSwiftJava.a" "$objects"/*.o
    copy_program "$mac/SwiftJavaMacros" "$library"
    cat > "$library/info.json" <<EOF
{ "schemaVersion": "1.0", "artifacts": { "SwiftJavaAndroid": { "type": "staticLibrary", "version": "$version",
  "variants": [{ "path": "libSwiftJava.a", "supportedTriples": ["$TRIPLE"],
    "staticLibraryMetadata": { "headerPaths": ["include"], "moduleMapPath": "include/module.modulemap" } }] } } }
EOF

    # swift-syntax, at the version SwiftPM chose for swift-java. Salangane's macros link to it, on the Mac.
    syntax_version="$(perl -0777 -ne 'print $1 if /"identity" : "swift-syntax".*?"version" : "([^"]+)"/s' "$package/Package.resolved")"
    [ -n "$syntax_version" ] || fail "swift-syntax version not found"
    syntax_modules=(SwiftBasicFormat SwiftCompilerPlugin SwiftCompilerPluginMessageHandling SwiftDiagnostics SwiftIfConfig SwiftLexicalLookup SwiftOperators SwiftParser SwiftParserDiagnostics
        SwiftSyntax SwiftSyntaxBuilder SwiftSyntaxMacroExpansion SwiftSyntaxMacros SwiftSyntax509 SwiftSyntax510 SwiftSyntax600 SwiftSyntax601 SwiftSyntax602 SwiftSyntax603)
    syntax_objects=("$mac/_SwiftSyntaxCShims.o")
    for name in "${syntax_modules[@]}"; do
        # Intel Macs are not supported: their modules would double the size.
        mkdir "$syntax/include/$name.swiftmodule"
        cp "$mac/$name.swiftmodule"/arm64-apple-macos.swift{module,doc} "$syntax/include/$name.swiftmodule"
        # They name the Mac modules they needed. The compiler does not go back to them.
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

    # The Apache license comes with what is redistributed.
    cp "$sources/LICENSE.txt" "$tool"
    cp "$sources/LICENSE.txt" "$library"
    cp "$scratch/checkouts/swift-syntax/LICENSE.txt" "$syntax"
    for bundle in "${bundles[@]}"; do
        chmod -R u+w "$bundle"
        # These archives are public: better to fail than to leave someone's name in them.
        if grep -rlF "$HOME" "$bundle"; then fail "a personal path is left in these files"; fi
        ditto -c -k --norsrc --noextattr --keepParent "$bundle" "$bundle.zip"
        echo "$bundle.zip: $(swift package compute-checksum "$bundle.zip")"
    done
    echo "$versions" > "$made"
}

if [ $builds = yes ]; then make_binaries
elif [ "$(cat "$made" 2>/dev/null)" != "$versions" ]; then fail "no archives for these versions: run again without --no-build"
fi
[ $publish = yes ] || exit 0

# Not "latest": that place is for Salangane's own versions.
gh release create "$tag" --latest=false --title "swift-java $version, Swift $SWIFT" \
    --notes "Prebuilt [swift-java](https://github.com/swiftlang/swift-java) $version (Apache 2.0), downloaded by SwiftPM from \`Package.swift\`. Android arm64 library and Apple silicon Mac tool, with the [swift-syntax](https://github.com/swiftlang/swift-syntax) version it uses. For Swift $SWIFT only." \
    "${bundles[@]/%/.zip}"
for bundle in "${bundles[@]}"; do
    file="$(basename "$bundle.zip")"
    export NAME="${file%%.*}" URL="https://github.com/$repository/releases/download/$tag/$file" CHECKSUM="$(swift package compute-checksum "$bundle.zip")"
    perl -0777 -pi -e '
        my $new = ".binaryTarget(\n            name: \"$ENV{NAME}\",\n            url:\n                \"$ENV{URL}\",\n            checksum: \"$ENV{CHECKSUM}\"\n        )";
        s/\.binaryTarget\(\s*name: "\Q$ENV{NAME}\E",[^)]*\)/$new/ == 1 or die "Package.swift: target $ENV{NAME} not found\n"' Package.swift
done
echo "Release $tag published, Package.swift updated."
