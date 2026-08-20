# scx-deb

Debian/Ubuntu packaging for [sched-ext/scx](https://github.com/sched-ext/scx),
the collection of sched_ext schedulers and tools.

This repository contains **packaging material only**. It does not carry any
upstream source code: the `scx` sources are fetched from the upstream Git
repository at build time and combined with the `debian/` directory shipped
here to produce a buildable Debian source tree.

## Layout

- `debian/` - Debian packaging files (`control`, `changelog`, `rules`,
  `copyright`, `patches/`, `watch`, systemd unit, install manifest, etc.).
- `build.sh` - Helper script that produces an `orig` tarball from upstream
  and overlays `debian/` on top to yield a ready-to-build source package.
- `debian/sanitize-vendor-checksums.py` - Fixes up `vendor/*/.cargo-checksum.json`
  after stripping prebuilt Windows binaries from vendored Rust crates.

## Building a source package

Requirements: `git`, `cargo-1.91`, `python3`, `dpkg-dev`, and the build
dependencies listed in `debian/control`.

```sh
./build.sh
cd scx-<version>
dpkg-buildpackage -S -us -uc -d
```

To prepare source packages for both supported Ubuntu series from the same
vendored orig tarball, pass the series names to `build.sh`:

```sh
./build.sh noble resolute

(cd scx-<version>-noble && dpkg-buildpackage -S -us -uc -d)
(cd scx-<version>-resolute && dpkg-buildpackage -S -us -uc -d)
```

The generated source trees use distinct PPA revisions of the form
`<version>ppa1~ubuntu24.04.1` and `<version>ppa1~ubuntu26.04.1`, and their
changelog distribution fields target Noble and Resolute respectively. With no
series arguments, `build.sh` retains the version and distribution from the
repository's `debian/changelog`.

`build.sh`:

1. Reads the upstream version from `debian/changelog`.
2. Clones `sched-ext/scx` at the matching `v<version>` tag.
3. Vendors Rust crates, configures Cargo to use the vendor directory during
   offline builds, and sanitizes vendor checksums without removing vendored
   crate content.
4. Generates crate-specific DEP-5 copyright metadata from the final vendored
   source tree using each crate's `Cargo.toml` package metadata and bundled
   legal notices as a fallback.
5. Creates `scx_<version>.orig.tar.gz` (without `debian/` inside).
6. Overlays this branch's `debian/` directory to produce either the default
   source tree or one source tree per requested Ubuntu series.

## Upstream

- Project: <https://github.com/sched-ext/scx>
- Upstream releases are tracked via `debian/watch`.

## Maintainer

Andrea Righi &lt;arighi@nvidia.com&gt;
