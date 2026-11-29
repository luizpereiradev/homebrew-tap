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

Homebrew normally pours a **bottle**: the same environment, already built, so
a Mac needs neither the network to PyPI nor current developer tools. Bottles
are built and published only by [`bottle.yml`](.github/workflows/bottle.yml),
which the repository owner starts by hand on `main`, after the formula change
was reviewed and merged. It builds from the formula on `main` at that commit,
on GitHub's macOS runners, and attaches the bottles to this repository's
release `flib-<version>`. Nothing a pull request contains is built, loaded or
published by it.

Each bottle has a GitHub build provenance attestation:

```sh
gh attestation verify flib-*.bottle*.tar.gz --repo luizpereiradev/homebrew-tap
```

That proves the file was built by this repository's `bottle.yml`, from the
commit the attestation names, on a GitHub-hosted runner. It does not prove
anything about what that commit's formula or file-librarian's release
contain: for that, read the formula and the release it points to.

A bottle holds only what the formula built: the hash-checked packages,
PyYAML built from its hash-checked sdist, and flib built from the release
tarball. GitHub has no macOS 27 runner yet; macOS 27 pours the macOS 26
bottle. Without a bottle for your macOS, `brew install` builds the same thing
on your Mac (it then needs the network, and Homebrew requires current
developer tools).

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
request moves the formula to it. Nothing else needs regenerating: the pinned
versions and hashes are read from that release's `uv.lock` and
`build-constraints.txt` at build time.

```sh
VERSION=0.1.0   # the tag without its v
URL="https://github.com/luizpereiradev/file-librarian/archive/refs/tags/v$VERSION.tar.gz"
SHA=$(curl -fsSL "$URL" | shasum -a 256 | cut -d' ' -f1)
git switch -c "flib-$VERSION"
# The new url and sha256; the old version's bottle block goes (bottle.yml writes the new one).
sed -i '' -e "s|^  url .*|  url \"$URL\"|" -e "s|^  sha256 .*|  sha256 \"$SHA\"|" Formula/flib.rb
perl -0pi -e 's/\n  bottle do\n.*?\n  end\n//s' Formula/flib.rb
git commit -am "flib $VERSION" && git push -u origin "flib-$VERSION"
gh pr create --fill
```

1. Wait for the pull request's **Tests**: `brew test-bot` audits, builds,
   tests and bottles the formula on each macOS, and pours and checks that
   bottle. Review the diff.
2. Merge it (squash). Until step 3 there is no bottle for the new version,
   so `brew install` builds from source in between.
3. Publish: `gh workflow run bottle.yml --ref main` (or Actions > Bottles).
   It builds on macOS 15 and 26 from `main`, pours and checks each bottle,
   uploads them to the release `flib-<version>`, and commits the `bottle do`
   block to `main`.
4. Then run `gh workflow run tests.yml --ref main`: it installs the
   published bottle as users get it and tests it. (Commits pushed by a
   workflow's own token start no workflow.)

The pre-release note in `brew info` and the caveats goes away by itself for a
version without letters. If a release needs a different Python, change
`depends_on "python@3.x"` and the `virtualenv_create` line together.

## CI

- [`tests.yml`](.github/workflows/tests.yml): on pull requests, `brew
  test-bot` (style, `audit --strict`, a from-source build, `brew test`,
  linkage, a bottle that is poured and checked, then discarded) on macOS 15
  and 26. On `main`, the formula as users get it is installed and tested.
  Both run [`check-install.sh`](.github/check-install.sh): it fails if the
  interpreter the schedule would run is not `var/flib/bin/flib-python`, loads
  Python by a versioned Cellar path, is not validly signed, is not itself the
  running process, or if running flib writes bytecode into the keg.
- [`bottle.yml`](.github/workflows/bottle.yml): by hand only, on `main`, by
  the repository owner. Its build jobs are read-only; only its publish job
  can write (`contents: write` for the release and the bottle block,
  `id-token`/`attestations: write` for the provenance), and it builds
  nothing. It pushes the bottle block to `main` with the workflow's own
  token: if branch protection or a ruleset is added to `main`, give GitHub
  Actions a bypass for it, or that push (and so the publish) fails.
- Actions are pinned by commit SHA, jobs get the least permissions they need,
  `brew` gets a GitHub token only for `audit --online` (never in a build,
  which runs code from PyPI), and zizmor lints the workflows.

`brew test` (offline) checks `flib --version` exactly, the MCP server import,
`flib check-config` and a whole `flib simulate` on a generated configuration
with the offline provider.

## License

[MIT](LICENSE).
