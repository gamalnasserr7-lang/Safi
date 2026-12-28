#!/usr/bin/env bash
# بيتأكد إن اللي هننشره APK كامل بمحرك التنزيل، مش نسخة واجهة بس.
#
# الاستخدام: verify-release-artifacts.sh <incoming-dir> <out-dir>
#
# بينجح (0) بس لو:
#   - مفيش أي ملف اسمه فيه ui-only
#   - فيه apk-mode.txt مكتوب فيه full
#   - فيه APK واحد بالظبط
# أي حالة تانية بتفشل (1) وبتكتب سبب واضح في اللوج.
set -euo pipefail

incoming="${1:-}"
out="${2:-}"

fail() {
  echo "::error title=release-artifact-check::$*"
  exit 1
}

[ -n "$incoming" ] || fail "usage: verify-release-artifacts.sh <incoming-dir> <out-dir>"
[ -d "$incoming" ] || fail "incoming dir not found: $incoming"
[ -n "$out" ] || fail "usage: verify-release-artifacts.sh <incoming-dir> <out-dir>"

echo "--- artifact check ---"
find "$incoming" -type f -printf '%p %s\n' | sort || true

if find "$incoming" -type f -name '*ui-only*' | grep -q .; then
  fail "a UI-only artifact is present; a build without the download engine must never be published"
fi

mode_file="$(find "$incoming" -type f -name 'apk-mode.txt' | head -1)"
[ -n "$mode_file" ] || fail "no apk-mode.txt in the artifacts, so the build mode cannot be verified"
mode="$(tr -d '[:space:]' < "$mode_file")"
echo "apk mode: $mode"
[ "$mode" = "full" ] || fail "artifact mode is '$mode', not 'full'"

apk_count="$(find "$incoming" -type f -name '*.apk' | wc -l | tr -d ' ')"
echo "apk files: $apk_count"
[ "$apk_count" = "1" ] || fail "expected exactly one APK, found $apk_count"

apk="$(find "$incoming" -type f -name '*.apk' | head -1)"
echo "apk: $apk ($(wc -c < "$apk") bytes)"
mkdir -p "$out"
echo "release artifact check passed"
