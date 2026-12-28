#!/usr/bin/env bash
set -euo pipefail

# Incremental checker for Aurora Silicon p3s/user4k kernel changes since AURORA_COMMIT.
# Uses a lightweight treeless partial clone (~100 MB) in .cache/aurora-linux.
#
# Usage:
#   ./scripts/check-aurora.sh [--diff <output.patch>]

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=../versions.env
source "${ROOT_DIR}/versions.env"

DIFF_OUT=""
if [ "${1:-}" = "--diff" ]; then
    DIFF_OUT="${2:?--diff requires an output path}"
fi

CACHE_DIR="${ROOT_DIR}/.cache/aurora-linux"
AURORA_URL="https://github.com/aurora-silicon/linux.git"

mkdir -p "${ROOT_DIR}/.cache"

if [ ! -d "${CACHE_DIR}/.git" ]; then
    echo "==> Creating treeless partial clone of aurora-silicon/linux..."
    git clone --filter=blob:none --no-checkout --branch main "${AURORA_URL}" "${CACHE_DIR}"
else
    echo "==> Fetching aurora-silicon/linux main..."
    git -C "${CACHE_DIR}" fetch --filter=blob:none origin main
fi

# Make sure our watermark commit is present
if ! git -C "${CACHE_DIR}" cat-file -e "${AURORA_COMMIT}^{commit}" 2>/dev/null; then
    git -C "${CACHE_DIR}" fetch --filter=blob:none origin "${AURORA_COMMIT}"
fi

NEW_HEAD="$(git -C "${CACHE_DIR}" rev-parse --short origin/main)"
echo "==> Watermark: ${AURORA_COMMIT}  ->  origin/main: ${NEW_HEAD}"

if [ "$(git -C "${CACHE_DIR}" rev-parse "${AURORA_COMMIT}")" = "$(git -C "${CACHE_DIR}" rev-parse origin/main)" ]; then
    echo "Already up to date with aurora-silicon/linux main."
    exit 0
fi

echo ""
echo "=== 1. Merged PRs mentioning user4k / subpage / userpages / p3s ==="
git -C "${CACHE_DIR}" log --first-parent --merges --oneline \
    --grep='user4k\|subpage\|userpages\|p3s' -i \
    "${AURORA_COMMIT}..origin/main" || true

echo ""
echo "=== 2. ABI WATCH: changes to tools/aurora-userpages/ or include/uapi/ ==="
git -C "${CACHE_DIR}" diff --stat "${AURORA_COMMIT}..origin/main" -- \
    tools/aurora-userpages include/uapi/linux/prctl.h || true

echo ""
echo "=== 3. Changes to pure p3s files (manifests/p3s-added-files.txt) ==="
mapfile -t ADDED_FILES < "${ROOT_DIR}/manifests/p3s-added-files.txt"
git -C "${CACHE_DIR}" diff --stat "${AURORA_COMMIT}..origin/main" -- "${ADDED_FILES[@]}" || true

echo ""
echo "=== 4. Newly added files matching user4k/subpage/userpages ==="
git -C "${CACHE_DIR}" diff --name-status --diff-filter=A "${AURORA_COMMIT}..origin/main" | \
    grep -iE 'user4k|subpage|userpages|p3s' || echo "(none)"

echo ""
echo "=== 5. Changes to shared upstream files (manifests/p3s-modified-files.txt) ==="
echo "(Review carefully — shared files may also contain unrelated Aurora changes.)"
mapfile -t MOD_FILES < "${ROOT_DIR}/manifests/p3s-modified-files.txt"
git -C "${CACHE_DIR}" diff --stat "${AURORA_COMMIT}..origin/main" -- "${MOD_FILES[@]}" || true

if [ -n "${DIFF_OUT}" ]; then
    echo ""
    echo "==> Writing pure-p3s file delta to ${DIFF_OUT}"
    git -C "${CACHE_DIR}" diff "${AURORA_COMMIT}..origin/main" -- "${ADDED_FILES[@]}" > "${DIFF_OUT}"
    echo "Wrote $(wc -l < "${DIFF_OUT}") lines."
fi
