#!/bin/bash
#
# Build a Debian source package by:
#   1. Cloning upstream sched-ext/scx at the tag matching debian/changelog.
#   2. Vendoring Rust crates and stripping prebuilt Windows binaries.
#   3. Packing the result as scx_<version>.orig.tar.gz (no debian/ inside).
#   4. Overlaying this branch's debian/ directory on top to produce one or
#      more ready-to-build source trees.
#
# Run from the root of the packaging-only branch (where debian/ lives).
# Pass one or more Ubuntu series to prepare distinct source trees for them,
# for example: ./build.sh noble resolute stonking

set -e

UPSTREAM_URL="${UPSTREAM_URL:-https://github.com/sched-ext/scx}"
SUPPORTED_SERIES="noble resolute stonking"

if [[ ! -d debian ]]; then
    echo "ERROR: run from the packaging branch root (debian/ not found)"
    exit 1
fi

PKG_ROOT="$(pwd)"

usage() {
    echo "Usage: $0 [noble] [resolute] [stonking]"
}

seen_series=""
for series in "$@"; do
    if [[ " $SUPPORTED_SERIES " != *" $series "* ]]; then
        echo "ERROR: unsupported Ubuntu series: $series"
        usage
        exit 2
    fi
    if [[ " $seen_series " == *" $series "* ]]; then
        echo "ERROR: duplicate Ubuntu series: $series"
        usage
        exit 2
    fi
    seen_series+=" $series"
done

# Upstream version = changelog version minus the Debian revision and any
# repack suffix (e.g. 1.1.1+ds-1 -> 1.1.1).
version=$(dpkg-parsechangelog -l debian/changelog -SVersion)
upstream_version="${version%-*}"
upstream_tag="v${upstream_version%%+*}"

orig_dir="scx-${upstream_version}"
orig_tarball="scx_${upstream_version}.orig.tar.gz"

# Idempotent: clean any leftovers from a previous run.
rm -rf "$orig_dir" "$orig_tarball"
for series in "$@"; do
    rm -rf "${orig_dir}-${series}"
done

# 1. Clone upstream at the matching tag.
echo "Cloning ${UPSTREAM_URL} at ${upstream_tag}..."
git clone --depth 1 --branch "$upstream_tag" "$UPSTREAM_URL" "$orig_dir"
rm -rf "$orig_dir/.git"

# 2. Vendor Rust crates and sanitize checksums.
(
    cd "$orig_dir"
    # `cargo vendor` only prints the source-replacement configuration; it
    # does not enable the vendor directory itself.  Keep upstream's existing
    # Cargo configuration (notably its aliases) and append that configuration
    # to it, so the offline Launchpad build resolves crates from ./vendor.
    mkdir -p .cargo
    cargo_bin="${CARGO:-cargo-1.91}"
    if ! command -v "$cargo_bin" >/dev/null; then
        echo "ERROR: $cargo_bin is required to vendor the Rust dependencies"
        exit 1
    fi
    "$cargo_bin" vendor >> .cargo/config.toml
    python3 "$PKG_ROOT/debian/sanitize-vendor-checksums.py" \
        --copyright "$PKG_ROOT/debian/copyright"
)

# 3. Create the orig tarball (no debian/ inside).
echo "Creating orig tarball..."
tar --create --gzip \
    --owner=0 --group=0 --numeric-owner \
    --file "$orig_tarball" \
    "$orig_dir"

# 4. Overlay debian/ to produce one or more source build trees.
prepare_source_tree() {
    local source_root="$1"
    local series="${2:-}"
    local ubuntu_version=""
    local series_version=""

    if [[ "$source_root" != "$orig_dir" ]]; then
        cp -a "$orig_dir" "$source_root"
    fi
    cp -r debian "$source_root/"

    if [[ -n "$series" ]]; then
        case "$series" in
            noble) ubuntu_version="24.04" ;;
            resolute) ubuntu_version="26.04" ;;
            stonking) ubuntu_version="26.10" ;;
        esac
        series_version="${version}ppa1~ubuntu${ubuntu_version}.1"
        sed -i \
            "1s/^scx ([^)]*) [^;]*;/scx (${series_version}) ${series};/" \
            "$source_root/debian/changelog"
    fi

    # Carry crate-specific DEP-5 metadata for the exact vendored source.
    python3 "$source_root/debian/update-vendor-copyright" \
        --source-root "$source_root"
}

source_trees=()
if (( $# == 0 )); then
    prepare_source_tree "$orig_dir"
    source_trees+=("$orig_dir")
else
    for series in "$@"; do
        source_root="${orig_dir}-${series}"
        prepare_source_tree "$source_root" "$series"
        source_trees+=("$source_root")
    done
    rm -rf "$orig_dir"
fi

echo "Done."
ls -ltrah "$orig_tarball"
for source_root in "${source_trees[@]}"; do
    echo
    echo "Next: cd $source_root && dpkg-buildpackage -S -us -uc -d"
done
