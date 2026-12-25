#!/usr/bin/env bash
# Source this file in either iOS recipe before invoking Flutter or Xcode.
# Do not pass an inherited feature flag, gateway or xcconfig into the build.
cone_ios_environment() {
  local name
  while IFS= read -r name; do
    case "$name" in BUZZ_*) unset "$name" ;; esac
  done < <(compgen -e)
  unset DART_DEFINES XCODE_XCCONFIG_FILE FLUTTER_TARGET GIT_DIR GIT_WORK_TREE
  define="$(cone/mobile/build-env.sh)" || return 1
  [[ "$define" == --dart-define=BUZZ_RELAY_URL=https://?* && "$define" != *$'\n'* ]] || {
    echo "mobile build expects one validated relay definition" >&2
    return 1
  }
}
