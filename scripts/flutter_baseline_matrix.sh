#!/usr/bin/env bash
set -uo pipefail

# Add or remove Flutter refs here. Keep `stable` as the moving stable channel.
matrix_versions=(stable 3.29.3 3.24.5 3.19.6)
flutter_repository='https://github.com/flutter/flutter.git'
project_org='cm.loopingbinary.baseline'
project_name='baseline_app'

parse_machine_version() {
  local machine_json framework_version dart_version
  machine_json=$(cat)
  framework_version=$(printf '%s\n' "$machine_json" | sed -n 's/.*"frameworkVersion"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)
  dart_version=$(printf '%s\n' "$machine_json" | sed -n 's/.*"dartSdkVersion"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)
  [ -n "$framework_version" ] && [ -n "$dart_version" ] || return 1
  printf '%s %s\n' "$framework_version" "$dart_version"
}

if [ "${1:-}" = '--dry-run' ]; then
  printf 'Matrix label | parsed Flutter version | Dart version | folder | project name | org\n'
  for label in "${matrix_versions[@]}"; do
    folder=${label//./_}
    case "$label" in
      stable) machine='{"frameworkVersion":"fixture-stable","dartSdkVersion":"fixture-dart"}' ;;
      3.29.3) machine='{"frameworkVersion":"3.29.3","dartSdkVersion":"3.7.2"}' ;;
      3.24.5) machine='{"frameworkVersion":"3.24.5","dartSdkVersion":"3.5.4"}' ;;
      3.19.6) machine='{"frameworkVersion":"3.19.6","dartSdkVersion":"3.3.4"}' ;;
    esac
    read -r actual_version dart_version < <(printf '%s\n' "$machine" | parse_machine_version)
    printf '%s | %s | %s | %s | %s | %s\n' "$label" "$actual_version" "$dart_version" "$folder" "$project_name" "$project_org"
  done
  exit 0
fi

workspace=$(mktemp -d "${TMPDIR:-/tmp}/lbpay-flutter-baselines.XXXXXX")
report_file="${CM_BUILD_DIR:-$PWD}/baseline-engine-report.md"
logs_dir="${CM_BUILD_DIR:-$PWD}/baseline-logs"
mkdir -p "$logs_dir"
failures=0

cleanup() { rm -rf "$workspace"; }
trap cleanup EXIT

cat > "$report_file" <<'EOF'
| Matrix label | Flutter version | Dart version | armeabi-v7a APK bytes | arm64-v8a APK bytes | libflutter.so armeabi-v7a compressed bytes | libflutter.so arm64-v8a compressed bytes |
|---|---|---|---:|---:|---:|---:|
EOF

append_row() {
  printf '| %s | %s | %s | %s | %s | %s | %s |\n' "$1" "$2" "$3" "$4" "$5" "$6" "$7" >> "$report_file"
}

fail_step() {
  local label=$1 step=$2 log_file=$3
  echo "FAILED: $label ($step). Last 40 lines of $log_file:" >&2
  tail -n 40 "$log_file" >&2 || true
  failures=1
}

apk_bytes() { stat -f%z "$1" 2>/dev/null || stat -c%s "$1"; }

zip_compressed_bytes() {
  unzip -lv "$1" | awk -v wanted="$2" '$NF == wanted && $1 ~ /^[0-9]+$/ { print $3; found = 1 } END { if (!found) exit 1 }'
}

build_baseline() {
  local label=$1 folder=${1//./_} ref=$1
  local sdk_dir="$workspace/flutter_$folder" app_dir="$workspace/$folder"
  local clone_log="$logs_dir/${folder}-clone.log"
  local machine_log="$logs_dir/${folder}-version.log"
  local create_log="$logs_dir/${folder}-create.log"
  local build_log="$logs_dir/${folder}-build.log"
  local size_log="$logs_dir/${folder}-sizes.log"
  local actual_version='N/A' dart_version='N/A' remote_ref ref_status flutter_bin
  local arm_bytes arm64_bytes flutter_arm_bytes flutter_arm64_bytes
  : > "$clone_log"; : > "$machine_log"; : > "$create_log"; : > "$build_log"; : > "$size_log"

  if [ "$ref" = stable ]; then remote_ref='refs/heads/stable'; else remote_ref="refs/tags/$ref"; fi
  if [ "$ref" = stable ]; then
    git ls-remote --exit-code --heads "$flutter_repository" "$remote_ref" > "$clone_log" 2>&1
  else
    git ls-remote --exit-code --tags --refs "$flutter_repository" "$remote_ref" > "$clone_log" 2>&1
  fi
  ref_status=$?
  if [ "$ref_status" -eq 2 ]; then
    append_row "$label" 'N/A' 'N/A' 'SKIPPED (ref missing)' 'SKIPPED' 'SKIPPED' 'SKIPPED'
    return 0
  elif [ "$ref_status" -ne 0 ]; then
    fail_step "$label" 'ref lookup' "$clone_log"
    append_row "$label" 'N/A' 'N/A' 'FAILED (ref lookup)' 'FAILED' 'FAILED' 'FAILED'
    return 0
  fi

  if ! git clone --depth 1 --branch "$ref" "$flutter_repository" "$sdk_dir" > "$clone_log" 2>&1; then
    fail_step "$label" clone "$clone_log"
    append_row "$label" 'N/A' 'N/A' 'FAILED (clone)' 'FAILED' 'FAILED' 'FAILED'
    return 0
  fi
  flutter_bin="$sdk_dir/bin/flutter"
  if ! "$flutter_bin" --version --machine > "$machine_log" 2>&1; then
    fail_step "$label" 'flutter version' "$machine_log"
    append_row "$label" 'N/A' 'N/A' 'FAILED (version)' 'FAILED' 'FAILED' 'FAILED'
    return 0
  fi
  if ! read -r actual_version dart_version < <(parse_machine_version < "$machine_log"); then
    fail_step "$label" 'version parsing' "$machine_log"
    append_row "$label" 'N/A' 'N/A' 'FAILED (version parse)' 'FAILED' 'FAILED' 'FAILED'
    return 0
  fi

  if ! "$flutter_bin" create --platforms android --project-name "$project_name" --org "$project_org" "$app_dir" > "$create_log" 2>&1; then
    fail_step "$label" 'flutter create' "$create_log"
    append_row "$label" "$actual_version" "$dart_version" 'FAILED (create)' 'FAILED' 'FAILED' 'FAILED'
    return 0
  fi
  if ! (cd "$app_dir" && "$flutter_bin" build apk --release --split-per-abi --target-platform android-arm,android-arm64 --obfuscate --split-debug-info=build/symbols) > "$build_log" 2>&1; then
    fail_step "$label" 'APK build' "$build_log"
    append_row "$label" "$actual_version" "$dart_version" 'FAILED (build)' 'FAILED' 'FAILED' 'FAILED'
    return 0
  fi

  local apk_arm="$app_dir/build/app/outputs/flutter-apk/app-armeabi-v7a-release.apk"
  local apk_arm64="$app_dir/build/app/outputs/flutter-apk/app-arm64-v8a-release.apk"
  if [ ! -f "$apk_arm" ] || [ ! -f "$apk_arm64" ]; then
    printf 'Expected APKs missing: %s and/or %s\n' "$apk_arm" "$apk_arm64" > "$build_log"
    fail_step "$label" 'APK output check' "$build_log"
    append_row "$label" "$actual_version" "$dart_version" 'FAILED (APK missing)' 'FAILED' 'FAILED' 'FAILED'
    return 0
  fi
  if ! {
    arm_bytes=$(apk_bytes "$apk_arm") || exit 1
    arm64_bytes=$(apk_bytes "$apk_arm64") || exit 1
    flutter_arm_bytes=$(zip_compressed_bytes "$apk_arm" 'lib/armeabi-v7a/libflutter.so') || exit 1
    flutter_arm64_bytes=$(zip_compressed_bytes "$apk_arm64" 'lib/arm64-v8a/libflutter.so') || exit 1
  } > "$size_log" 2>&1; then
    fail_step "$label" 'APK size extraction' "$size_log"
    append_row "$label" "$actual_version" "$dart_version" 'FAILED (size read)' 'FAILED' 'FAILED' 'FAILED'
    return 0
  fi
  append_row "$label" "$actual_version" "$dart_version" "$arm_bytes" "$arm64_bytes" "$flutter_arm_bytes" "$flutter_arm64_bytes"
  echo "Completed matrix label $label (Flutter $actual_version, Dart $dart_version)"
}

for version in "${matrix_versions[@]}"; do build_baseline "$version"; done
cat "$report_file"
if [ "$failures" -ne 0 ]; then
  echo 'One or more Flutter baseline steps failed; remaining versions were still attempted.' >&2
  exit 1
fi
