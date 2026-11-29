#!/bin/bash
# Checks an installed flib (CI only): what its LaunchAgents would run, and that
# running it writes nothing into the keg. Never loads an agent.
set -euo pipefail

prefix="$(brew --prefix)"
libexec="$(brew --prefix flib)/libexec"
python="${libexec}/bin/python"
stamp="$(mktemp)"

# Running flib compiles nothing at run time: the formula compiled the bytecode.
"${prefix}/bin/flib" --version
if find "$(brew --prefix flib)/" -name '*.pyc' -newer "${stamp}" | grep -q .; then
  echo "::error::running flib wrote bytecode into the keg" >&2
  exit 1
fi

if ! "${python}" -I -B -c 'import file_librarian.scheduler.homebrew' 2>/dev/null; then
  echo "::warning::this release of flib predates its Homebrew interpreter (scheduler.homebrew); not checked"
  exit 0
fi

interpreter="${prefix}/var/flib/bin/flib-python"
made="$("${python}" -I -B -c 'from file_librarian import scheduler; print(scheduler.prepare_interpreter())')"
recorded="$("${python}" -I -B -c 'from file_librarian import scheduler; print(scheduler.program()[0])')"
echo "made: ${made}"
echo "agents would run: ${recorded}"
test "${made}" = "${interpreter}"
test "${recorded}" = "${interpreter}"

otool -L "${interpreter}"
if otool -L "${interpreter}" | grep -q '/Cellar/python@'; then
  echo "::error::flib-python loads Python by a versioned Cellar path" >&2
  exit 1
fi
codesign --verify --strict "${interpreter}"
codesign -dv "${interpreter}" 2>&1 | grep -E '^(Identifier|CodeDirectory)'

# The process is flib-python itself, not Homebrew's shared Python.app.
running="$("${interpreter}" -I -B -c '
import ctypes, os
buffer = ctypes.create_string_buffer(4096)
ctypes.CDLL("/usr/lib/libproc.dylib").proc_pidpath(os.getpid(), buffer, 4096)
print(buffer.value.decode())')"
echo "process: ${running}"
test "${running}" = "$(realpath "${interpreter}")"
"${interpreter}" -I -B -m file_librarian --version
