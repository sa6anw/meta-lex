#!/usr/bin/env bash
# Generate a private opkg feed from locally built Yocto IPK files.
#
# Output layout:
#   feed/<ipk-architecture>/Packages
#   feed/<ipk-architecture>/Packages.gz
#   feed/<ipk-architecture>/*.ipk
#
# Official package indexes are fetched from the same three URLs used by
# Calculinux /etc/opkg/base-feeds.conf.

set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
BUILD_DIR="${BUILD_DIR:-"$ROOT/build"}"
DEPLOY_IPK="${DEPLOY_IPK:-"$BUILD_DIR/tmp/deploy/ipk"}"
FEED_DIR="${FEED_DIR:-"$ROOT/feed"}"

FEED_BASE="${FEED_BASE:-https://opkg.calculinux.org/ipk/walnascar/continuous}"
OFFICIAL_FEEDS="${OFFICIAL_FEEDS:-all cortexa7t2hf-neon-vfpv4 luckfox_lyra}"

# Optional offline override. This legacy format contains package names only,
# so it cannot distinguish architectures. Prefer the live feed indexes.
OFFICIAL_PACKAGES="${OFFICIAL_PACKAGES:-}"

# Set to 1 to include -dbg/-dev/-doc/-src/-ptest packages.
INCLUDE_AUX="${INCLUDE_AUX:-0}"

# Recipes whose packages are always included, even when the official feed
# has a package with the same name (e.g. a bbappended ffmpeg).
FORCE_RECIPES="${FORCE_RECIPES:-}"

usage() {
    cat <<EOF
Usage: $(basename "$0") [official-packages.txt]

Build an architecture-specific private opkg feed from locally built IPKs,
excluding packages already present in the official Calculinux feeds.

Environment:
  BUILD_DIR          BitBake build directory (default: $ROOT/build)
  DEPLOY_IPK         IPK deploy directory (default: BUILD_DIR/tmp/deploy/ipk)
  FEED_DIR           Output directory (default: $ROOT/feed)
  FEED_BASE          Official feed base URL
  OFFICIAL_FEEDS     Space-separated feed indexes (default: all cortexa7t2hf-neon-vfpv4 luckfox_lyra)
  OFFICIAL_PACKAGES  Optional offline package-name list (coarse, architecture-independent)
  INCLUDE_AUX=1      Include -dbg/-dev/-doc/-src/-ptest packages
  FORCE_RECIPES      Space-separated recipes whose packages are always included
EOF
}

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
    usage
    exit 0
fi
if [[ $# -gt 1 ]]; then
    usage >&2
    exit 2
fi
if [[ $# -eq 1 ]]; then
    OFFICIAL_PACKAGES="$1"
fi

[[ -d "$DEPLOY_IPK" ]] || {
    echo "ERROR: IPK deploy directory not found: $DEPLOY_IPK" >&2
    exit 1
}
command -v python3 >/dev/null 2>&1 || {
    echo "ERROR: python3 is required." >&2
    exit 1
}
command -v ar >/dev/null 2>&1 || {
    echo "ERROR: ar (binutils) is required to inspect IPK files." >&2
    exit 1
}

if [[ -n "$OFFICIAL_PACKAGES" ]]; then
    echo "Comparison     : local package-name list ($OFFICIAL_PACKAGES)"
else
    echo "Official feeds : $FEED_BASE"
    echo "Architectures  : $OFFICIAL_FEEDS"
fi
echo "IPK source     : $DEPLOY_IPK"
echo "Feed output    : $FEED_DIR"
echo "Include aux    : $INCLUDE_AUX"
echo "Force recipes  : ${FORCE_RECIPES:-(none)}"
echo

python3 - "$OFFICIAL_PACKAGES" "$FEED_BASE" "$OFFICIAL_FEEDS" \
    "$DEPLOY_IPK" "$FEED_DIR" "$INCLUDE_AUX" "$FORCE_RECIPES" <<'PY'
from pathlib import Path
from email.parser import Parser
import gzip
import hashlib
import io
import os
import shutil
import subprocess
import sys
import tarfile
import tempfile
import urllib.request

official_file_arg, feed_base, feeds_arg, deploy_arg, output_arg, aux_arg, force_arg = sys.argv[1:]
force_recipes = set(force_arg.split())
feed_base = feed_base.rstrip("/")
feed_arches = feeds_arg.split()
deploy_dir = Path(deploy_arg).resolve()
feed_dir = Path(output_arg).resolve()
include_aux = aux_arg == "1"
aux_suffixes = ("-dbg", "-dev", "-doc", "-src", "-ptest")

def parse_control_text(text: str) -> dict:
    message = Parser().parsestr(text)
    return {key: str(value) for key, value in message.items()}

def read_official_indexes():
    """Return {(package, architecture)} pairs from official feed indexes."""
    if official_file_arg:
        path = Path(official_file_arg)
        if not path.is_file():
            raise SystemExit(f"ERROR: package list not found: {path}")
        names = {
            line.strip().split()[0]
            for line in path.read_text(encoding="utf-8").splitlines()
            if line.strip() and not line.lstrip().startswith("#")
        }
        # Legacy text files have no architecture metadata.
        return names, set()

    exact = set()
    names = set()
    for arch in feed_arches:
        url = f"{feed_base}/{arch}/Packages.gz"
        print(f"Downloading {url}")
        request = urllib.request.Request(
            url, headers={"User-Agent": "generate-feed.sh/2.0"}
        )
        try:
            with urllib.request.urlopen(request, timeout=60) as response:
                compressed = response.read()
            content = gzip.decompress(compressed).decode("utf-8", errors="replace")
        except Exception as exc:
            raise SystemExit(
                f"ERROR: failed to download/parse official index:\n  {url}\n  {exc}"
            )

        count_before = len(exact)
        for stanza in content.split("\n\n"):
            fields = parse_control_text(stanza)
            package = fields.get("Package", "").strip()
            architecture = fields.get("Architecture", "").strip()
            if package and architecture:
                exact.add((package, architecture))
                names.add(package)
        print(f"  {len(exact) - count_before} package/architecture entries found")

    if not exact:
        raise SystemExit("ERROR: official indexes contained no valid package entries.")
    return names, exact

def read_ipk_control(ipk: Path) -> dict:
    """Read control metadata from an IPK ar archive."""
    listing = subprocess.run(
        ["ar", "t", str(ipk)], check=True, text=True,
        stdout=subprocess.PIPE, stderr=subprocess.PIPE,
    ).stdout.splitlines()

    control_member = next(
        (name for name in listing
         if name == "control.tar" or name.startswith("control.tar.")),
        None,
    )
    if control_member is None:
        raise RuntimeError("control.tar archive not found")

    result = subprocess.run(
        ["ar", "p", str(ipk), control_member], check=True,
        stdout=subprocess.PIPE, stderr=subprocess.PIPE,
    )
    with tarfile.open(fileobj=io.BytesIO(result.stdout), mode="r:*") as archive:
        member = next(
            (item for item in archive.getmembers()
             if item.isfile() and Path(item.name).name == "control"),
            None,
        )
        if member is None:
            raise RuntimeError("control file missing from control archive")
        stream = archive.extractfile(member)
        if stream is None:
            raise RuntimeError("could not extract control file")
        return parse_control_text(stream.read().decode("utf-8", errors="replace"))

def md5sum(path: Path) -> str:
    digest = hashlib.md5()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()

official_names, official_pairs = read_official_indexes()

ipks = sorted(deploy_dir.rglob("*.ipk"))
if not ipks:
    raise SystemExit(f"ERROR: no .ipk files found below {deploy_dir}")

selected = []
errors = []
seen_files = set()

for ipk in ipks:
    try:
        fields = read_ipk_control(ipk)
        package = fields.get("Package", "").strip()
        architecture = fields.get("Architecture", "").strip()
        version = fields.get("Version", "").strip()

        if not package or not architecture or not version:
            raise RuntimeError(
                "required control field missing (Package, Architecture or Version)"
            )

        if not include_aux and package.endswith(aux_suffixes):
            continue

        if official_file_arg:
            already_official = package in official_names
        else:
            # An 'all' package is architecture-independent and satisfies a
            # device package lookup; otherwise require the exact architecture.
            already_official = (
                (package, architecture) in official_pairs
                or (architecture != "all" and (package, "all") in official_pairs)
            )

        forced = fields.get("OE", "").strip() in force_recipes

        if already_official and not forced:
            continue

        filename = ipk.name
        identity = (architecture, filename)
        if identity in seen_files:
            raise RuntimeError(f"duplicate IPK filename for architecture: {filename}")
        seen_files.add(identity)
        selected.append((ipk, package, architecture, version, fields))
    except Exception as exc:
        errors.append((ipk, str(exc)))

if errors:
    for path, error in errors:
        print(f"ERROR: {path}: {error}", file=sys.stderr)
    raise SystemExit(f"Aborting: {len(errors)} IPK file(s) could not be inspected.")

# Build in a temporary sibling directory. Do not destroy the previous feed
# unless the new complete feed has been generated and validated.
feed_dir.parent.mkdir(parents=True, exist_ok=True)
stage = Path(tempfile.mkdtemp(prefix=f".{feed_dir.name}.tmp-", dir=feed_dir.parent))
try:
    indexes = {}
    total_bytes = 0

    for source, package, architecture, version, fields in selected:
        arch_dir = stage / architecture
        arch_dir.mkdir(parents=True, exist_ok=True)

        destination = arch_dir / source.name
        if destination.exists():
            raise SystemExit(
                f"ERROR: two IPKs would create the same filename: "
                f"{architecture}/{source.name}"
            )
        shutil.copy2(source, destination)

        size = destination.stat().st_size
        total_bytes += size

        # Filename is relative to the architecture-specific Packages index.
        fields["Filename"] = source.name
        fields["Size"] = str(size)
        fields["MD5Sum"] = md5sum(destination)

        lines = []
        for key, value in fields.items():
            value_lines = str(value).splitlines() or [""]
            lines.append(f"{key}: {value_lines[0]}")
            lines.extend(f" {line}" for line in value_lines[1:])
        indexes.setdefault(architecture, []).append("\n".join(lines))

    for architecture, entries in sorted(indexes.items()):
        entries.sort(key=lambda entry: tuple(
            next((line.split(": ", 1)[1] for line in entry.splitlines()
                  if line.startswith(f"{key}: ")), "")
            for key in ("Package", "Version")
        ))

        text = "\n\n".join(entries) + "\n"
        arch_dir = stage / architecture
        (arch_dir / "Packages").write_text(text, encoding="utf-8")
        with (arch_dir / "Packages.gz").open("wb") as output:
            with gzip.GzipFile(fileobj=output, mode="wb", mtime=0) as compressed:
                compressed.write(text.encode("utf-8"))

        # Read back the gzip index and verify every indexed file exists.
        with gzip.open(arch_dir / "Packages.gz", "rt", encoding="utf-8") as source:
            check_text = source.read()
        if check_text != text:
            raise SystemExit(f"ERROR: generated index verification failed: {architecture}")
        for stanza in check_text.strip().split("\n\n"):
            entry = parse_control_text(stanza)
            filename = entry.get("Filename", "")
            if not filename or not (arch_dir / filename).is_file():
                raise SystemExit(
                    f"ERROR: index points to missing package: "
                    f"{architecture}/{filename}"
                )

    # Avoid replacing the output with a partial or empty result unexpectedly.
    # An empty feed is valid, but it should be explicit in the console.
    if feed_dir.exists():
        shutil.rmtree(feed_dir)
    os.replace(stage, feed_dir)

except Exception:
    shutil.rmtree(stage, ignore_errors=True)
    raise
except BaseException:
    shutil.rmtree(stage, ignore_errors=True)
    raise

print()
print(f"Local IPKs scanned : {len(ipks)}")
print(f"Official packages  : {len(official_names) if official_file_arg else len(official_pairs)}")
print(f"Private packages   : {len(selected)}")
print(f"Private feed size  : {total_bytes / (1024 * 1024):.2f} MiB")
print(f"Feed directory     : {feed_dir}")

if indexes:
    print("\nGenerated feeds:")
    for architecture, entries in sorted(indexes.items()):
        print(
            f"  {architecture}: {len(entries)} packages "
            f"-> {feed_dir / architecture / 'Packages.gz'}"
        )
else:
    print("\nNo private packages found. Empty feed directory generated.")
PY
