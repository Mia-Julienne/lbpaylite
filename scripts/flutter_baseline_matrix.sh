#!/usr/bin/env bash
set -uo pipefail

flutter_repository='https://github.com/flutter/flutter.git'
workspace=$(mktemp -d "${TMPDIR:-/tmp}/lbpay-flutter-baselines.XXXXXX")
report_file="${CM_BUILD_DIR:-$PWD}/baseline-engine-report.md"
logs_dir="${CM_BUILD_DIR:-$PWD}/baseline-logs"
mkdir -p "$logs_dir"
failures=0

cleanup() {
  rm -rf "$workspace"
}
trap cleanup EXIT

cat > "$report_file" <<'EOF'
| Flutter version | Dart version | armeabi-v7a APK bytes | arm64-v8a APK bytes | libflutter.so armeabi-v7a compressed bytes | libflutter.so arm64-v8a compressed bytes |
|---|---:|---:|---:|---:|---:|
EOF

append_row() {
  printf '| %s | %s | %s | %s | %s | %s |\n' "$1" "$2" "$3" "$4" "$5" "$6" >> "$report_file"
}

apk_bytes() {
  stat -f%z "$1" 2>/dev/null || stat -c%s "$1"
}

zip_compressed_bytes() {
  local apk=$1
  local entry=$2
  unzip -lv "$apk" | awk -v wanted="$entry" '$NF == wanted && $1 ~ /^[0-9]+$/ { print $3; found = 1 } END { if (!found) exit 1 }'
}

build_baseline() {
  local label=$1
  local ref=$2
  local slug=${label//./_}
  local sdk_dir="$workspace/flutter_$slug"
  local log_file="$logs_dir/$slug.log"
  local remote_ref
  local ref_status
  local flutter_bin
  local dart_bin
  local version_output
  local flutter_version
  local dart_output
  local dart_version
  local project_name
  local app_dir
  local apk_arm
  local apk_arm64
  local arm_bytes
  local arm64_bytes
  local flutter_arm_bytes
  local flutter_arm64_bytes

  : > "$log_file"
  if [ "$ref" = stable ]; then
    remote_ref='refs/heads/stable'
    git ls-remote --exit-code --heads "$flutter_repository" "$remote_ref" >> "$log_file" 2>&1
    ref_status=$?
    if [ "$ref_status" -eq 2 ]; then
      append_row 'current stable' 'N/A' 'SKIPPED (stable ref missing)' 'SKIPPED' 'SKIPPED' 'SKIPPED'
      return 0
    elif [ "$ref_status" -ne 0 ]; then
      append_row 'current stable' 'N/A' 'FAILED (remote lookup)' 'FAILED' 'FAILED' 'FAILED'
      failures=1
      return 0
    fi
  else
    remote_ref="refs/tags/$ref"
    git ls-remote --exit-code --tags --refs "$flutter_repository" "$remote_ref" >> "$log_file" 2>&1
    ref_status=$?
    if [ "$ref_status" -eq 2 ]; then
      append_row "$ref" 'N/A' 'SKIPPED (tag missing)' 'SKIPPED' 'SKIPPED' 'SKIPPED'
      return 0
    elif [ "$ref_status" -ne 0 ]; then
      append_row "$ref" 'N/A' 'FAILED (remote lookup)' 'FAILED' 'FAILED' 'FAILED'
      failures=1
      return 0
    fi
  fi

  echo "Cloning Flutter $ref" | tee -a "$log_file"
  if ! git clone --depth 1 --branch "$ref" "$flutter_repository" "$sdk_dir" >> "$log_file" 2>&1; then
    append_row "$label" 'N/A' 'FAILED (clone)' 'FAILED' 'FAILED' 'FAILED'
    failures=1
    return 0
  fi

  flutter_bin="$sdk_dir/bin/flutter"
  dart_bin="$sdk_dir/bin/dart"
  if ! version_output=$("$flutter_bin" --version 2>&1); then
    printf '%s\n' "$version_output" >> "$log_file"
    append_row "$label" 'N/A' 'FAILED (version)' 'FAILED' 'FAILED' 'FAILED'
    failures=1
    return 0
  fi
  flutter_version=$(printf '%s\n' "$version_output" | awk 'NR == 1 { print $2 }')
  if ! dart_output=$("$dart_bin" --version 2>&1); then
    printf '%s\n' "$dart_output" >> "$log_file"
    append_row "$flutter_version" 'N/A' 'FAILED (Dart version)' 'FAILED' 'FAILED' 'FAILED'
    failures=1
    return 0
  fi
  dart_version=$(printf '%s\n' "$dart_output" | sed -n 's/^Dart SDK version: \([^ ]*\).*/\1/p')
  project_name="baseline_${flutter_version//./_}"
  app_dir="$workspace/$project_name"
  echo "Flutter $flutter_version; Dart $dart_version; creating $project_name" | tee -a "$log_file"
  if ! "$flutter_bin" create --platforms android "$app_dir" >> "$log_file" 2>&1; then
    append_row "$flutter_version" "${dart_version:-N/A}" 'FAILED (create)' 'FAILED' 'FAILED' 'FAILED'
    failures=1
    return 0
  fi
  if ! (cd "$app_dir" && "$flutter_bin" build apk --release --split-per-abi --target-platform android-arm,android-arm64 --obfuscate --split-debug-info=build/symbols) >> "$log_file" 2>&1; then
    append_row "$flutter_version" "${dart_version:-N/A}" 'FAILED (build)' 'FAILED' 'FAILED' 'FAILED'
    failures=1
    return 0
  fi

  apk_arm="$app_dir/build/app/outputs/flutter-apk/app-armeabi-v7a-release.apk"
  apk_arm64="$app_dir/build/app/outputs/flutter-apk/app-arm64-v8a-release.apk"
  if [ ! -f "$apk_arm" ] || [ ! -f "$apk_arm64" ]; then
    append_row "$flutter_version" "${dart_version:-N/A}" 'FAILED (APK missing)' 'FAILED' 'FAILED' 'FAILED'
    failures=1
    return 0
  fi
  if ! arm_bytes=$(apk_bytes "$apk_arm") || ! arm64_bytes=$(apk_bytes "$apk_arm64") || \
     ! flutter_arm_bytes=$(zip_compressed_bytes "$apk_arm" 'lib/armeabi-v7a/libflutter.so') || \
     ! flutter_arm64_bytes=$(zip_compressed_bytes "$apk_arm64" 'lib/arm64-v8a/libflutter.so'); then
    append_row "$flutter_version" "${dart_version:-N/A}" 'FAILED (size read)' 'FAILED' 'FAILED' 'FAILED'
    failures=1
    return 0
  fi

  append_row "$flutter_version" "${dart_version:-N/A}" "$arm_bytes" "$arm64_bytes" "$flutter_arm_bytes" "$flutter_arm64_bytes"
  echo "Completed Flutter $flutter_version" | tee -a "$log_file"
}

build_baseline 'current stable' stable
for version in 3.29.3 3.27.4 3.24.5 3.22.3 3.19.6; do
  build_baseline "$version" "$version"
done

cat "$report_file"
if [ "$failures" -ne 0 ]; then
  echo 'One or more Flutter baseline builds failed; remaining versions were still attempted.' >&2
  exit 1
fi
