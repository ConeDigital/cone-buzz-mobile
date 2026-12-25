# The Cone phone app's recipes (Cone iOS). Upstream's root
# Justfile is never edited, so this file is invoked on its own, from the
# repository root, with upstream's pinned just (bin/just, hermit):
#
#   just -f cone/mobile/cone-mobile.just <recipe>
#
# Recipes run from the repository root. No recipe leaves a tracked file outside
# cone/ changed: the rebrand is applied to the working copy and put back.

set working-directory := "../.."

# List the recipes.
default:
    @just -f cone/mobile/cone-mobile.just --list

# Apply the identity, pictures and strings to a clean working copy.
cone-mobile-apply:
    cone/mobile/rebrand.sh apply

# Restore only files from the last successful apply.
cone-mobile-restore:
    cone/mobile/rebrand.sh restore

# On a clean tree: apply, print every user-visible "Buzz" no keep row covers (target 0), restore.
cone-mobile-measure:
    cone/mobile/rebrand.sh measure

# Apply, scan, measure, assert identity, plists and pictures, restore: one verdict.
cone-mobile-check:
    cone/mobile/rebrand.sh check

# The selftest and the mutation test, in throwaway copies (never this checkout).
cone-mobile-test:
    bash cone/mobile/apply-test.sh

# Every path that differs from the tag in cone/mobile/UPSTREAM is Cone's.
cone-mobile-shallow-check:
    cone/mobile/shallow-check.sh

# A simulator debug build of the Cone app (unsigned), with upstream's pinned toolchain.
cone-mobile-build-sim:
    #!/usr/bin/env bash
    set -euo pipefail
    [[ "$(uname -s)" == Darwin ]] || { echo "cone-mobile-build-sim: macOS only" >&2; exit 2; }
    . bin/activate-hermit >/dev/null
    cone/mobile/shallow-check.sh
    source cone/mobile/ios-env.sh
    cone_ios_environment
    trap 'exit 130' INT TERM
    # A refused apply owns no files. The child rolls back a partial apply.
    cone/mobile/rebrand.sh apply || exit 1
    trap 'cone/mobile/rebrand.sh finish' EXIT
    (flutter pub get --enforce-lockfile && flutter build ios --no-pub --simulator --debug "$define")
    apps=(build/ios/iphonesimulator/*.app)
    cone/mobile/check-app.sh "${apps[@]}"
    app="${apps[0]}"
    trap - EXIT
    cone/mobile/rebrand.sh finish
    echo "cone-mobile-build-sim: $app"

# (debug: the app runs while Xcode or `flutter attach` is attached, as every Flutter debug build on iOS; profile and release open from the home screen.)
# Install on one explicit iPhone UDID using automatic development signing. Supply mode then UDID.
cone-mobile-dev mode="debug" device="":
    #!/usr/bin/env bash
    set -euo pipefail
    MODE={{quote(mode)}}
    DEVICE={{quote(device)}}
    [[ "$(uname -s)" == Darwin ]] || { echo "cone-mobile-dev: macOS only" >&2; exit 2; }
    case "$MODE" in debug) CONFIG=Debug ;; profile) CONFIG=Profile ;; release) CONFIG=Release ;;
      *) echo "cone-mobile-dev: mode is debug, profile or release, not '$MODE'" >&2; exit 2 ;; esac
    [[ "$DEVICE" =~ ^[0-9A-Fa-f]{8}-[0-9A-Fa-f]{16}$ || "$DEVICE" =~ ^[0-9A-Fa-f]{40}$ ]] || {
      echo "cone-mobile-dev requires an explicit iPhone UDID after the build mode" >&2
      exit 2
    }
    . bin/activate-hermit >/dev/null
    cone/mobile/shallow-check.sh
    source cone/mobile/ios-env.sh
    cone_ios_environment
    trap 'exit 130' INT TERM
    # A refused apply owns no files. The child rolls back a partial apply.
    cone/mobile/rebrand.sh apply || exit 1
    trap 'cone/mobile/rebrand.sh finish' EXIT
    team="$(sed -nE 's/^BUZZ_DEVELOPMENT_TEAM *= *([A-Z0-9]+).*/\1/p' cone/mobile/AppOverrides.xcconfig)"
    echo "cone-mobile-dev: $CONFIG for device $DEVICE, automatic signing, team $team"
    # Generate the Dart settings first. Only the explicit device recipe signs.
    # `flutter build ios` would add -allowProvisioningDeviceRegistration.
    (flutter pub get --enforce-lockfile && flutter build ios --no-pub --config-only "--$MODE" "$define")
    derived="build/cone-dev"
    xcodebuild -workspace ios/Runner.xcworkspace -scheme Runner -configuration "$CONFIG" \
      -destination "id=$DEVICE" -derivedDataPath "$derived" -allowProvisioningUpdates build
    apps=("$derived/Build/Products/$CONFIG-iphoneos/"*.app)
    cone/mobile/check-app.sh "${apps[@]}"
    app="${apps[0]}"
    codesign -dvv "$app" 2>&1 | grep -E '^(Authority|TeamIdentifier)=' | sed -n '1,2p'
    xcrun devicectl device install app --device "$DEVICE" "$app"
    trap - EXIT
    cone/mobile/rebrand.sh finish
    echo "cone-mobile-dev: installed $app on $DEVICE"
