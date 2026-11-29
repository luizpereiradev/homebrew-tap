# luizpereiradev/tap

Homebrew formulae for [file-librarian](https://github.com/luizpereiradev/file-librarian),
the `flib` command that keeps your Mac's Downloads folder organized.

```sh
brew install luizpereiradev/tap/flib
flib init        # a few questions and a trial on copies of your files
flib simulate    # shows what it would do, without moving anything
                 # (it classifies for real: excerpts go to your provider)
```

macOS on Apple silicon only. `brew info luizpereiradev/tap/flib` shows the
version it installs; when that is a pre-release (such as `0.1.0-rc1`), its
caveats say so.

## What it installs

- `flib`, in its own environment in `$(brew --prefix)/opt/flib/libexec`, on
  Homebrew's Python 3.15 (`python@3.15`).
- The MCP server (`flib mcp`) is included.
- Exactly the dependency versions in the `uv.lock` of the tagged release,
  every package file checked against its sha256 in that lock
  (`uv pip install --require-hashes`). The formula pins the release tarball
  by its sha256 and the tarball holds `uv.lock`, so the dependencies change
  only when the formula moves to another release. The lock already honours
  file-librarian's 7-day quarantine
  ([SECURITY.md](https://github.com/luizpereiradev/file-librarian/blob/main/SECURITY.md#supply-chain)).
- The build backends the lock does not cover (hatchling for flib;
  setuptools and Cython for PyYAML, which has no wheel for this Python and is
  built from its hash-checked sdist, without its optional C extension) come
  pinned with hashes from the release's `build-constraints.txt`, from
  v0.1.0-rc2 on. v0.1.0-rc1 has no such file: uv then picks them ignoring
  releases younger than 7 days.
- Bytecode compiled after pouring (`post_install`; bottles never carry it), so
  running flib writes nothing into the keg.

## Bottles

Homebrew normally pours a **bottle**: the same environment, built by this
repository's CI on GitHub's macOS runners from the formula above, so a Mac
needs neither the network to PyPI nor current developer tools. Bottles are
attached to this repository's releases (`flib-<version>`) with a GitHub build
provenance attestation:

```sh
gh attestation verify flib--*.bottle.tar.gz --repo luizpereiradev/homebrew-tap
```

A bottle holds only what the build above produced: the hash-checked
packages, PyYAML built from its hash-checked sdist, flib built from the
release tarball. Without a bottle for your macOS,
`brew install` builds the same thing on your Mac (it then needs the network,
and Homebrew requires current developer tools).

## The interpreter the schedule runs

A daily run, watch mode or the menu bar item do not run Homebrew's Python
directly: flib makes its own interpreter, `$(brew --prefix)/var/flib/bin/flib-python`,
the first time one of them is set up. It is a copy of Homebrew's real Python
interpreter that loads the Python framework through `opt` and is signed ad
hoc as `io.github.luizpereiradev.file-librarian.python`, next to a small
environment pointing at the keg's packages. It lives outside the versioned
keg, so it survives `brew upgrade flib` and patch upgrades of Python, and
running processes are that file, not Homebrew's shared `Python.app`. (This
needs file-librarian after v0.1.0-rc1; rc1 itself still records the
versioned keg path.)

## Updating

```sh
brew upgrade flib
flib schedule --refresh
```

The second command re-installs an existing daily run or watch mode and
rebuilds the menu bar item; with neither, it does nothing. The formula never
touches your LaunchAgents itself.

## Uninstalling

```sh
flib menu --remove
flib schedule --remove
brew uninstall flib
rm -rf "$(brew --prefix)/var/flib"
```

Your organized files, index, logs and configuration stay
([where they are](https://github.com/luizpereiradev/file-librarian/blob/main/docs/getting-started.md#uninstalling)).

## Moving the formula to a new release

When file-librarian tags a release (`vX.Y.Z` or `vX.Y.Z-rcN`), a pull
request with one commit moves the formula to it. Nothing else needs
regenerating: the pinned versions and hashes are read from that release's
`uv.lock` at build time.

```sh
VERSION=0.1.0   # the tag without its v
URL="https://github.com/luizpereiradev/file-librarian/archive/refs/tags/v$VERSION.tar.gz"
SHA=$(curl -fsSL "$URL" | shasum -a 256 | cut -d' ' -f1)
git switch -c "flib-$VERSION"
sed -i '' -e "s|^  url .*|  url \"$URL\"|" -e "s|^  sha256 .*|  sha256 \"$SHA\"|" Formula/flib.rb
git commit -am "flib $VERSION" && git push -u origin "flib-$VERSION"
gh pr create --fill
```

1. Wait for the pull request's **Tests** to pass: `brew test-bot` audits,
   builds, tests and bottles the formula on each macOS, and the bottle is
   poured and checked.
2. Publish: `gh workflow run publish.yml -f pull_request=<number> -f head_sha=<sha>`
   (or Actions > Publish bottles). It uploads the bottles to the release
   `flib-<version>`, adds the `bottle do` block to the formula and pushes to
   `main`, which closes the pull request.
3. **Tests** on `main` then installs the published bottle and tests it.

The pre-release note in `brew info` and the caveats goes away by itself for a
version without letters. When the formula moves past `v0.1.0-rc1`, remove the
rc1 exception in its `test do` block. If a release needs a different Python,
change `depends_on "python@3.x"` and the `virtualenv_create` line together.

## CI

- [`tests.yml`](.github/workflows/tests.yml): on pull requests, `brew
  test-bot` (style, `audit --strict`, a from-source build, `brew test`,
  linkage, the bottle) on macOS 15 and 26, then the bottle is poured and
  checked. On `main`, the formula as users get it is installed and tested.
  Both run [`check-install.sh`](.github/check-install.sh): it fails if the
  interpreter the schedule would run is not `var/flib/bin/flib-python`, loads
  Python by a versioned Cellar path, is not validly signed, is not itself the
  running process, or if running flib writes bytecode into the keg.
- [`publish.yml`](.github/workflows/publish.yml): only by hand
  (`workflow_dispatch`, so never from a fork), on `main`; the only job with
  write access (`contents: write`, for the release and the push).
- Actions are pinned by commit SHA, jobs get the least permissions they need,
  `brew` gets a GitHub token only for `audit --online` and publishing (never
  in a build, which runs code from PyPI), and zizmor lints the workflows.

`brew test` (offline) checks `flib --version` exactly, the MCP server import,
`flib check-config` and a whole `flib simulate` on a generated configuration
with the offline provider.

## License

[MIT](LICENSE).
