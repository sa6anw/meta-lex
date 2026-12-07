#!/usr/bin/env bash
# Publish feed/ to the gh-pages branch, served by GitHub Pages.
#
# gh-pages holds a single commit that is replaced on every publish, so old
# IPKs do not pile up in the repository history.
#
#   ./publish-feed.sh            commit and force-push gh-pages to origin
#   ./publish-feed.sh --no-push  only build the commit locally
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FEED_DIR="${FEED_DIR:-"$ROOT/feed"}"
REMOTE="${REMOTE:-origin}"
BRANCH="${BRANCH:-gh-pages}"
PUSH=1
[[ "${1:-}" == "--no-push" ]] && PUSH=0

die() {
    echo "ERROR: $*" >&2
    exit 1
}

compgen -G "$FEED_DIR/*/Packages.gz" >/dev/null ||
    die "No feed in $FEED_DIR. Run ./build.sh (or ./generate-feed.sh) first."

FEED_URL=""
if url="$(git -C "$ROOT" remote get-url "$REMOTE" 2>/dev/null)"; then
    # git@github.com:owner/repo.git or https://github.com/owner/repo(.git)
    if [[ "$url" =~ github\.com[:/]([^/]+)/([^/]+)$ ]]; then
        owner="${BASH_REMATCH[1],,}"
        repo="${BASH_REMATCH[2]%.git}"
        FEED_URL="https://$owner.github.io/$repo"
    fi
fi

STAGE="$(mktemp -d)"
INDEX_DIR="$(mktemp -d)"
trap 'rm -rf "$STAGE" "$INDEX_DIR"' EXIT

cp -a "$FEED_DIR"/. "$STAGE/"
touch "$STAGE/.nojekyll"

{
    echo '<!DOCTYPE html><html><head><meta charset="utf-8"><title>meta-lex feed</title></head><body>'
    echo '<h1>meta-lex opkg feed</h1>'
    echo '<p>For Calculinux on Luckfox Lyra. Add to <code>/etc/opkg/</code>:</p><pre>'
    for dir in "$STAGE"/*/; do
        arch="$(basename "$dir")"
        echo "src/gz lex-$arch ${FEED_URL:-<feed-url>}/$arch"
    done
    echo '</pre><ul>'
    for dir in "$STAGE"/*/; do
        arch="$(basename "$dir")"
        echo "<li><a href=\"$arch/Packages\">$arch</a>: $(grep -c '^Package:' "$dir/Packages") packages</li>"
    done
    echo "</ul><p>Published $(date -u +%Y-%m-%dT%H:%MZ) from $(git -C "$ROOT" rev-parse --short HEAD 2>/dev/null || echo unknown).</p></body></html>"
} >"$STAGE/index.html"

export GIT_DIR="$ROOT/.git" GIT_WORK_TREE="$STAGE"
export GIT_INDEX_FILE="$INDEX_DIR/index"
git add -A .
tree="$(git write-tree)"
commit="$(git commit-tree "$tree" -m "Feed from $(git rev-parse --short HEAD 2>/dev/null || echo unknown)")"
git update-ref "refs/heads/$BRANCH" "$commit"
echo "==> $BRANCH is now $commit"

if ((PUSH)); then
    git push --force "$REMOTE" "$BRANCH"
    [[ -n "$FEED_URL" ]] && echo "==> Feed: $FEED_URL/"
fi
