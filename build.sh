#!/usr/bin/env bash
# Build the recipes in packages.conf with Calculinux's own KAS setup, then
# generate the feed in feed/.
#
# Expected layout (override with CALCULINUX_DIR / BUILD_DIR):
#
#   lex/
#   ├── meta-calculinux/   checkout of github.com/Calculinux/meta-calculinux
#   └── meta-lex/          this repository; build/ holds the BitBake build
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

CALCULINUX_DIR="${CALCULINUX_DIR:-"$ROOT/../meta-calculinux"}"
BUILD_DIR="${BUILD_DIR:-"$ROOT/build"}"
FEED_DIR="${FEED_DIR:-"$ROOT/feed"}"
PACKAGES_FILE="${PACKAGES_FILE:-"$ROOT/packages.conf"}"

KAS_SOURCE="$CALCULINUX_DIR/kas-luckfox-lyra-bundle.yaml"
KAS_DIR="$CALCULINUX_DIR/.kas"
KAS_FILE="$KAS_DIR/meta-lex.generated.yaml"

# kas-container only mounts the Calculinux checkout, so the layer is copied
# into it for the duration of the build.
STAGED_LAYER="$CALCULINUX_DIR/.meta-lex"

die() {
    echo "ERROR: $*" >&2
    exit 1
}

cleanup() {
    # cargo-update-recipe-crates writes <recipe>-crates.inc into the staged
    # copy; keep them so they can be committed.
    if [[ -d "$STAGED_LAYER" ]]; then
        while IFS= read -r -d '' inc; do
            rel="${inc#"$STAGED_LAYER"/}"
            if ! cmp -s "$inc" "$ROOT/$rel"; then
                cp -a "$inc" "$ROOT/$rel"
                echo "==> Updated $rel"
            fi
        done < <(find "$STAGED_LAYER" -name '*-crates.inc' -print0)
    fi
    rm -rf "$STAGED_LAYER"
    rm -f "$KAS_FILE"
}

trap cleanup EXIT

[[ -d "$CALCULINUX_DIR" ]] || die "Calculinux checkout not found: $CALCULINUX_DIR"
[[ -f "$KAS_SOURCE" ]] || die "KAS configuration not found: $KAS_SOURCE"
[[ -f "$PACKAGES_FILE" ]] || die "packages.conf not found: $PACKAGES_FILE"

PACKAGES=()
FORCED=()
while read -r recipe flag; do
    [[ -n "$recipe" ]] || continue
    PACKAGES+=("$recipe")
    case "${flag:-}" in
        "") FORCED+=("$recipe") ;;
        new-only) ;;
        *) die "Unknown flag '$flag' for $recipe in $PACKAGES_FILE" ;;
    esac
done < <(sed -e 's/[[:space:]]*#.*$//' "$PACKAGES_FILE")
((${#PACKAGES[@]} > 0)) || die "No recipes in $PACKAGES_FILE"

echo "==> Recipes:"
printf '    %s\n' "${PACKAGES[@]}"

mkdir -p "$BUILD_DIR" "$KAS_DIR"

echo "==> Staging layer in $STAGED_LAYER"
rm -rf "$STAGED_LAYER"
mkdir -p "$STAGED_LAYER"
cp -a "$ROOT/conf" "$STAGED_LAYER/"
for dir in "$ROOT"/recipes-*; do
    cp -a "$dir" "$STAGED_LAYER/"
done

echo "==> Writing $KAS_FILE"
python3 - "$KAS_SOURCE" "$KAS_FILE" <<'PY'
import sys
from pathlib import Path

source, output = Path(sys.argv[1]), Path(sys.argv[2])
lines = source.read_text().splitlines(keepends=True)

try:
    repo = next(i for i, l in enumerate(lines)
                if l.startswith("  ") and l.strip() == "meta-calculinux:")
    layers = next(i for i in range(repo + 1, min(repo + 10, len(lines)))
                  if lines[i].strip() == "layers:")
except StopIteration:
    raise SystemExit("meta-calculinux: layers: not found in the KAS file")

lines.insert(layers + 1, "      .meta-lex:\n")
output.write_text("".join(lines))
PY

# Recipes that use cargo-update-recipe-crates need their crates.inc
# generated before they can be built.
CRATE_TASKS=""
for recipe in "${PACKAGES[@]}"; do
    if grep -qs cargo-update-recipe-crates "$ROOT"/recipes-*/"$recipe"/"$recipe"_*.bb; then
        CRATE_TASKS+="bitbake -c update_crates $recipe && "
    fi
done

echo "==> Building"
export KAS_BUILD_DIR="$BUILD_DIR"
# The layer repos kas clones (poky, meta-arm, ...) live next to Calculinux.
export KAS_WORK_DIR="${KAS_WORK_DIR:-"$CALCULINUX_DIR"}"
"$CALCULINUX_DIR/kas-container" shell "$KAS_FILE" -c \
    "${CRATE_TASKS}bitbake ${PACKAGES[*]}"

echo "==> Generating feed"
BUILD_DIR="$BUILD_DIR" FEED_DIR="$FEED_DIR" FORCE_RECIPES="${FORCED[*]}" \
    "$ROOT/generate-feed.sh"

echo "==> Done. Publish with ./publish-feed.sh"
