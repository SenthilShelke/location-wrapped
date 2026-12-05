#!/bin/bash
set -euo pipefail
# No secrets or account enrollment required in unsigned mode.
project_root="$(cd "$(dirname "$0")/.." && pwd)"
mode="${1:---unsigned}"
build_number="${2:-1}"
case "$build_number" in ''|*[!0-9]*|0) echo 'Build number must be a positive integer.' >&2; exit 2;; esac
output_dir="$project_root/.release-build"
mkdir -p "$output_dir"
if [ "$mode" = '--unsigned' ]; then
    scheme='LocationRecap-Preflight'
    configuration='Preflight'
    signing_args=(CODE_SIGNING_ALLOWED=NO)
elif [ "$mode" = '--signed' ]; then
    : "${APPLE_TEAM_ID:?Set APPLE_TEAM_ID to your paid developer team ID.}"
    scheme='LocationRecap'
    configuration='Release'
    signing_args=("DEVELOPMENT_TEAM=$APPLE_TEAM_ID" CODE_SIGNING_ALLOWED=YES -allowProvisioningUpdates)
else
    echo 'Usage: scripts/archive-testflight.sh [--unsigned|--signed] [build-number]' >&2
    exit 2
fi
mode_name="${mode#--}"
archive="$output_dir/LocationRecap-$mode_name-$build_number.xcarchive"
xcodebuild -project "$project_root/LocationRecap.xcodeproj" -scheme "$scheme" \
    -configuration "$configuration" -destination 'generic/platform=iOS' \
    -derivedDataPath "$output_dir/DerivedData" -archivePath "$archive" \
    "CURRENT_PROJECT_VERSION=$build_number" "${signing_args[@]}" archive
python3 "$project_root/scripts/validate-release.py" "$archive" "$mode"
