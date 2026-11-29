# luizpereiradev/tap

Homebrew formulae for [file-librarian](https://github.com/luizpereiradev/file-librarian),
the `flib` command that keeps your Mac's Downloads folder organized.

```sh
brew install luizpereiradev/tap/flib
flib init        # a few questions and a trial on copies of your files
flib simulate    # shows what it would do, without moving anything
```

macOS only. `brew info luizpereiradev/tap/flib` shows the version it
installs; when that is a pre-release (such as `0.1.0-rc1`), its caveats say
so.

## What it installs

- `flib`, in its own environment in `$(brew --prefix)/opt/flib/libexec`, on
  Homebrew's Python 3.15 (`python@3.15`). uv is needed only to build it.
- The MCP server (`flib mcp`) is included.
- Exactly the dependency versions in the `uv.lock` of the tagged release,
  each file checked against its sha256 in that lock: the same guarantee as
  file-librarian's `scripts/install.sh`. The formula pins the release tarball
  by its sha256, and the tarball holds `uv.lock`, so the dependencies change
  only when the formula moves to another release. The lock already honours
  file-librarian's 7-day quarantine
  ([SECURITY.md](https://github.com/luizpereiradev/file-librarian/blob/main/SECURITY.md#supply-chain)).
- The build downloads those packages from PyPI, so `brew install` needs the
  network (the formula declares it, for the build only). The build backend
  (hatchling), and the build tools of a package that has no wheel for this
  Python, are not in the lock: uv picks them as `scripts/install.sh` does,
  ignoring releases younger than 7 days.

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
```

Your organized files, index, logs and configuration stay
([where they are](https://github.com/luizpereiradev/file-librarian/blob/main/docs/getting-started.md#uninstalling)).

## Moving the formula to a new release

When file-librarian tags a release (`vX.Y.Z`), one commit here moves the
formula to it. Nothing else needs regenerating: the pinned versions and
hashes are read from that release's `uv.lock` at install time.

```sh
VERSION=0.1.0
URL="https://github.com/luizpereiradev/file-librarian/archive/refs/tags/v$VERSION.tar.gz"
SHA=$(curl -fsSL "$URL" | shasum -a 256 | cut -d' ' -f1)
sed -i '' -e "s|^  url .*|  url \"$URL\"|" -e "s|^  sha256 .*|  sha256 \"$SHA\"|" Formula/flib.rb
git commit -am "flib $VERSION" && git push
```

CI then audits, installs and tests the formula on macOS. The pre-release
note in `brew info` and the caveats goes away by itself for a version without
letters. If a release needs a different Python, change `depends_on
"python@3.x"` and the `virtualenv_create` line together.

## CI

[`.github/workflows/tests.yml`](.github/workflows/tests.yml) runs `brew style`,
`brew audit --strict --online`, a from-source install, `brew test` (offline:
`flib --version`, the MCP server import, `flib check-config` and a whole
`flib simulate` on a generated configuration with the offline provider) and
`brew linkage`, on every push and pull request. Actions are pinned by commit
SHA, jobs get read-only permissions, and the workflows are linted by zizmor.

## License

[MIT](LICENSE).
