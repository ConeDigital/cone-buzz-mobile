#!/usr/bin/env bash
# Check the actual built product before installing it or accepting a CI run.
set -euo pipefail

[[ $# == 1 && -d "$1" ]] || { echo "expected one built application" >&2; exit 1; }
app="$1"
check() {
  local file="$1" key="$2" want="$3" have
  have="$(plutil -extract "$key" raw -o - "$file")" || exit 1
  [[ "$have" == "$want" ]] || { echo "$file $key expected $want, got $have" >&2; exit 1; }
  printf '%s = %s\n' "$key" "$have"
}

bundle=digital.cone.mobile
check "$app/Info.plist" CFBundleDisplayName Cone
check "$app/Info.plist" CFBundleName Cone
check "$app/Info.plist" CFBundleIdentifier "$bundle"
check "$app/Info.plist" BuzzAppGroupIdentifier "group.$bundle"

plugins=("$app"/PlugIns/*.appex)
[[ ${#plugins[@]} == 3 ]] || { echo "expected all three iOS extensions" >&2; exit 1; }
for plugin in NotificationService ShareExtension BuzzControls; do
  plist="$app/PlugIns/$plugin.appex/Info.plist"
  suffix="$plugin"
  if [[ "$plugin" == BuzzControls ]]; then suffix=Widgets; fi
  check "$plist" CFBundleIdentifier "$bundle.$suffix"
  if [[ "$plugin" != NotificationService ]]; then check "$plist" CFBundleDisplayName Cone; fi
  if [[ "$plugin" != BuzzControls ]]; then check "$plist" BuzzAppGroupIdentifier "group.$bundle"; fi
done
