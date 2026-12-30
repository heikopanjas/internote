#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
PROJECT="${ROOT}/Internote.xcodeproj"
SCHEME="Internote"
APP_NAME="Internote"
BUILD_DIR="${ROOT}/.build"
# Packages resolve to a fixed folder inside .build, never to Xcode's shared caches.
PACKAGES_DIR="${BUILD_DIR}/SourcePackages"
# SYMROOT must be absolute and passed explicitly. A relative value resolves inside each Swift package's checkout,
# and without it Xcode's global build-location preference can move the products directory. The same goes for OBJROOT, where
# Scripts/sync-strings.sh looks for the strings the compiler found. An archive needs its own folders and gets neither.
OBJROOT_DIR="${BUILD_DIR}/Intermediates"
SYMROOT_DIR="${BUILD_DIR}/Products"
DEBUG_APP="${SYMROOT_DIR}/Debug/${APP_NAME}.app"
# Tests build an ad-hoc signed copy. It goes elsewhere so it never replaces the signed Debug app, and has a bundle ID of its own
# so it never reads or writes the app's preferences.
TEST_SYMROOT_DIR="${BUILD_DIR}/TestProducts"
RESULT_BUNDLE="${BUILD_DIR}/TestResults.xcresult"
ARCHIVE_PATH="${BUILD_DIR}/${APP_NAME}.xcarchive"
EXPORT_PATH="${BUILD_DIR}/export"
EXPORT_PLIST="${ROOT}/exportOptions.plist"
VERSION="$(tr -d '[:space:]' <"${ROOT}/VERSION")"
RELEASE_ZIP="${BUILD_DIR}/${APP_NAME}-${VERSION}.zip"
PROFILE_NAME="Internote macOS"
PROFILE_APP_ID="8J2G689FCZ.com.panjas.internote"
PROFILES_DIR="${HOME}/Library/Developer/Xcode/UserData/Provisioning Profiles"
NOTARIZE_PROFILE="${NOTARIZE_PROFILE:-Panjas-Notarize}"
# Set by CI, whose notarytool profile is in a temporary keychain and whose run number becomes CFBundleVersion.
NOTARIZE_KEYCHAIN="${NOTARIZE_KEYCHAIN:-}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
# Also set by CI: the packages the tests ran with, from Scripts/package-versions.py. A release with others fails.
TESTED_PACKAGES="${TESTED_PACKAGES:-}"
RELEASE_PACKAGES="${BUILD_DIR}/${APP_NAME}-${VERSION}.packages.json"
# Apple Silicon only. Debug builds and tests name the architecture; an archive must use the generic destination.
DEBUG_DESTINATION="platform=macOS,arch=arm64"
RELEASE_DESTINATION="generic/platform=macOS"

TEST=false
RELEASE=false
CLEAN=false
NOTARIZE=false

usage() {
    cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Generate the Xcode project with XcodeGen and build Internote. Run from the repository root.
Apple Silicon (arm64) only.

Modes:
    (default)     Debug build -> ${DEBUG_APP}
    --test        Swift lint, tests (ad-hoc signed), and the 100% line coverage gate
    --release     Release archive and Developer ID export -> ${EXPORT_PATH}/${APP_NAME}.app,
                  packaged as ${RELEASE_ZIP}

Options:
    --clean       Clean build artifacts first (release always cleans)
    --notarize    Notarize and staple the exported release app (requires --release)
    -h, --help    Show this help message

Signed builds need the "${PROFILE_NAME}" provisioning profile in:
    ${PROFILES_DIR}

Notarization uses the notarytool keychain profile ${NOTARIZE_PROFILE}.
Override it with NOTARIZE_PROFILE=<name>, and its keychain with NOTARIZE_KEYCHAIN=<path>.
BUILD_NUMBER=<n> sets the build number of a release (1 by default).
TESTED_PACKAGES=<file> makes a release fail unless it is built with the packages in this file.
EOF
}

for arg in "$@"; do
    case "$arg" in
        --test) TEST=true ;;
        --release) RELEASE=true ;;
        --clean) CLEAN=true ;;
        --notarize) NOTARIZE=true ;;
        -h | --help)
            usage
            exit 0
            ;;
        *)
            echo "Error: unknown option: $arg" >&2
            usage >&2
            exit 2
            ;;
    esac
done

if [ "$NOTARIZE" = true ] && [ "$RELEASE" = false ]; then
    echo "Error: --notarize requires --release." >&2
    exit 1
fi

if [ "$TEST" = true ] && [ "$RELEASE" = true ]; then
    echo "Error: --test and --release cannot be combined." >&2
    exit 1
fi

if ! [[ "$BUILD_NUMBER" =~ ^[1-9][0-9]*$ ]]; then
    echo "Error: BUILD_NUMBER must be a positive whole number, not: ${BUILD_NUMBER}" >&2
    exit 1
fi

if [ "$RELEASE" = true ]; then
    CLEAN=true
    if [ -n "$TESTED_PACKAGES" ] && [ ! -f "$TESTED_PACKAGES" ]; then
        echo "Error: the list of tested packages is missing: ${TESTED_PACKAGES}" >&2
        exit 1
    fi
fi

require_tools() {
    if ! xcodebuild -version &>/dev/null; then
        echo "Error: xcodebuild requires a full Xcode installation. Select it with xcode-select -s." >&2
        exit 1
    fi
    if ! command -v xcodegen &>/dev/null; then
        echo "Error: XcodeGen is missing. Install it with: brew install xcodegen" >&2
        exit 1
    fi
}

generate_project() {
    echo "==> Generating project..."
    (cd "$ROOT" && xcodegen generate --quiet)
}

require_profile() {
    local file
    for file in "${PROFILES_DIR}"/*.provisionprofile; do
        [ -f "$file" ] || continue
        local decoded
        decoded="$(security cms -D -i "$file" 2>/dev/null)" || continue
        if [ "$(plutil -extract Name raw - <<<"$decoded" 2>/dev/null)" = "$PROFILE_NAME" ] &&
            [ "$(plutil -extract Entitlements.com\\.apple\\.application-identifier raw - <<<"$decoded" 2>/dev/null)" = "$PROFILE_APP_ID" ]; then
            return 0
        fi
    done
    echo "Error: the provisioning profile \"${PROFILE_NAME}\" for ${PROFILE_APP_ID} is not installed." >&2
    echo "Download it from the Apple Developer portal and copy it to:" >&2
    echo "  ${PROFILES_DIR}/<UUID>.provisionprofile" >&2
    exit 1
}

# With pipefail the exit status is still that of xcodebuild.
xcodebuild_common() {
    # With a list of tested packages Xcode must not look for newer ones.
    xcodebuild -project "$PROJECT" -scheme "$SCHEME" -derivedDataPath "$BUILD_DIR" -clonedSourcePackagesDirPath "$PACKAGES_DIR" \
        ${TESTED_PACKAGES:+-onlyUsePackageVersionsFromResolvedFile} "$@" 2>&1 |
        "${ROOT}/Scripts/hide-stale-files.sh"
}

clean_debug() {
    echo "==> Cleaning (Debug)..."
    xcodebuild_common -configuration Debug -destination "$DEBUG_DESTINATION" OBJROOT="$OBJROOT_DIR" SYMROOT="$SYMROOT_DIR" clean -quiet
}

build_debug() {
    require_profile
    if [ "$CLEAN" = true ]; then
        clean_debug
    fi
    echo "==> Building (Debug)..."
    xcodebuild_common -configuration Debug -destination "$DEBUG_DESTINATION" OBJROOT="$OBJROOT_DIR" SYMROOT="$SYMROOT_DIR" build -quiet
    if [ ! -d "$DEBUG_APP" ]; then
        echo "Error: the build reported success, but no app exists at ${DEBUG_APP}" >&2
        exit 1
    fi
    echo "==> Build complete: ${DEBUG_APP}"
}

run_tests() {
    # First, since it takes a second and the tests take minutes on a CI runner.
    echo "==> Linting..."
    xcrun swift-format lint --strict --recursive "${ROOT}/Internote" "${ROOT}/InternoteTests"
    echo "==> Testing the scripts..."
    "${ROOT}/Scripts/test-scripts.sh"
    if [ "$CLEAN" = true ]; then
        clean_debug
    fi
    rm -rf "$RESULT_BUNDLE"
    echo "==> Testing (ad-hoc signed)..."
    # Tests run ad-hoc signed, so they need neither the signing certificate nor the provisioning profile. They never use the real
    # keychain, and macOS doesn't start an app with keychain-access-groups but no profile, so the entitlements go too.
    xcodebuild_common -configuration Debug -destination "$DEBUG_DESTINATION" -resultBundlePath "$RESULT_BUNDLE" \
        OBJROOT="$OBJROOT_DIR" \
        SYMROOT="$TEST_SYMROOT_DIR" \
        INTERNOTE_BUNDLE_ID=com.panjas.internote.testhost \
        CODE_SIGN_STYLE=Manual \
        CODE_SIGN_IDENTITY=- \
        CODE_SIGN_ENTITLEMENTS= \
        DEVELOPMENT_TEAM= \
        PROVISIONING_PROFILE_SPECIFIER= \
        ENABLE_HARDENED_RUNTIME=NO \
        test -quiet
    echo "==> Checking the String Catalog..."
    "${ROOT}/Scripts/sync-strings.sh" --check
    echo "==> Checking coverage..."
    "${ROOT}/Scripts/coverage-gate.sh" "$RESULT_BUNDLE"
    echo "==> Checking the layout..."
    # The runner has another macOS than the one the layout is checked on by hand, so there it is only reported.
    "${ROOT}/Scripts/layout-gate.sh" ${GITHUB_ACTIONS:+--report} "$RESULT_BUNDLE"
    echo "==> Tests, lint, and coverage passed."
}

# notarytool with the credentials of the keychain profile.
notarytool() {
    xcrun notarytool "$@" --keychain-profile "$NOTARIZE_PROFILE" ${NOTARIZE_KEYCHAIN:+--keychain "$NOTARIZE_KEYCHAIN"}
}

check_notary_profile() {
    if notarytool history &>/dev/null; then
        return 0
    fi
    echo "Error: notarytool keychain profile not found: ${NOTARIZE_PROFILE}" >&2
    echo "Create it once with: xcrun notarytool store-credentials \"${NOTARIZE_PROFILE}\" --key AuthKey_<key-id>.p8 --key-id <key-id> --issuer <issuer-uuid>" >&2
    exit 1
}

build_release() {
    require_profile
    echo "==> Cleaning (Release)..."
    xcodebuild_common -destination "$RELEASE_DESTINATION" clean -quiet
    rm -rf "$ARCHIVE_PATH" "$EXPORT_PATH" "${BUILD_DIR}/${APP_NAME}.zip" "$RELEASE_PACKAGES"
    mkdir -p "$BUILD_DIR"

    echo "==> Archiving (Release)..."
    xcodebuild_common -configuration Release -destination "$RELEASE_DESTINATION" -archivePath "$ARCHIVE_PATH" \
        CURRENT_PROJECT_VERSION="$BUILD_NUMBER" archive -quiet
    echo "==> Checking the packages..."
    "${ROOT}/Scripts/package-versions.py" record "$RELEASE_PACKAGES"
    if [ -n "$TESTED_PACKAGES" ]; then
        "${ROOT}/Scripts/package-versions.py" check "$TESTED_PACKAGES" >/dev/null
    fi
    echo "==> Exporting with Developer ID signing..."
    xcodebuild -exportArchive -archivePath "$ARCHIVE_PATH" -exportPath "$EXPORT_PATH" -exportOptionsPlist "$EXPORT_PLIST" -quiet

    local app="${EXPORT_PATH}/${APP_NAME}.app" zip_path="${BUILD_DIR}/${APP_NAME}.zip"
    if [ "$NOTARIZE" = true ]; then
        check_notary_profile
        echo "==> Notarizing..."
        ditto -c -k --keepParent "$app" "$zip_path"
        # notarytool's exit status says nothing about the verdict, so the result decides.
        local result id
        result="$(notarytool submit "$zip_path" --wait --timeout 30m --output-format json)"
        rm -f "$zip_path"
        echo "$result"
        if [ "$(plutil -extract status raw - <<<"$result")" != "Accepted" ]; then
            id="$(plutil -extract id raw - <<<"$result")" && notarytool log "$id" >&2 || true
            echo "Error: Apple did not accept the app for notarization." >&2
            exit 1
        fi
        xcrun stapler staple "$app"
        spctl -a -vvv "$app"
    fi
    rm -f "$RELEASE_ZIP"
    ditto -c -k --sequesterRsrc --keepParent "$app" "$RELEASE_ZIP"
    echo "==> Build complete: ${app}"
    echo "==> Packaged: ${RELEASE_ZIP}"
}

require_tools
generate_project
echo "==> ${APP_NAME} ${VERSION}"

if [ "$TEST" = true ]; then
    run_tests
elif [ "$RELEASE" = true ]; then
    build_release
else
    build_debug
fi
