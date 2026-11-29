class Flib < Formula
  include Language::Python::Virtualenv

  desc "Keeps your Downloads folder organized: an AI names and files, code moves"
  homepage "https://github.com/luizpereiradev/file-librarian"
  url "https://github.com/luizpereiradev/file-librarian/archive/refs/tags/v0.1.0-rc1.tar.gz"
  sha256 "41340303da2bdf492490fd52eaf53681fd315dbc4de80fc6927d43b0e599f34e"
  license "MIT"

  livecheck do
    url :stable
    regex(/^v?(\d+(?:\.\d+)+)$/i)
  end

  bottle do
    root_url "https://github.com/luizpereiradev/homebrew-tap/releases/download/flib-0.1.0-rc1"
    rebuild 1
    sha256 cellar: :any, arm64_tahoe:   "09823d06aebdb01d55dccdad1ee5d696d96a208025440a3236fabae1a548a713"
    sha256 cellar: :any, arm64_sequoia: "0801f8edbb40db506e93a64dcadf9edd4c77140fec0c1a3112812d06e05b8284"
  end

  depends_on "uv" => :build
  # The lock has macOS wheels of cryptography for arm64 only: on Intel, uv would build
  # it from its sdist, with Rust.
  depends_on arch: :arm64
  depends_on :macos
  depends_on "python@3.15"

  # The Python packages come from the uv.lock inside the tarball above: every version
  # pinned and every package file checked against its sha256 in the lock. uv downloads
  # them from PyPI while building, so the build needs the network; post-install and
  # the test never do. The build backends the lock does not cover (hatchling for flib;
  # setuptools and Cython for PyYAML's sdist) are pinned with hashes in the tarball's
  # build-constraints.txt from v0.1.0-rc2 on; v0.1.0-rc1 has no such file, and uv
  # resolves them under the project's 7-day quarantine.
  allow_network_access! :build

  def install
    ENV["UV_PYTHON_DOWNLOADS"] = "never" # only the Homebrew Python declared above
    ENV["UV_CACHE_DIR"] = buildpath/".uv-cache"
    ENV["UV_NO_PROGRESS"] = "1"
    # PyYAML has no wheel for this Python and is built from its (hash-checked) sdist:
    # without its optional libyaml extension, so it never links to whatever libyaml
    # happens to be installed. flib reads only small YAML files.
    ENV["PYYAML_FORCE_LIBYAML"] = "0"

    virtualenv_create(libexec, "python3.15", system_site_packages: false)
    python = libexec/"bin/python"
    build = []
    if File.exist?("build-constraints.txt")
      build = ["--build-constraints", "build-constraints.txt", "--require-build-hashes"]
    end

    # Exactly the locked versions, with their hashes, including the `mcp` extra.
    system "uv", "export", "--frozen", "--no-dev", "--no-emit-project", "--extra", "mcp",
           "--no-header", "--output-file", "locked.txt"
    system "uv", "pip", "install", "--python", python, "--require-hashes",
           "--requirements", "locked.txt", *build
    # flib itself, from this tarball, and nothing more.
    system "uv", "pip", "install", "--python", python, "--no-deps", ".", *build
    system "uv", "pip", "check", "--python", python

    bin.install_symlink libexec/"bin/flib"
  end

  # The daily run, watch mode and menu bar item run flib-python, flib's own interpreter,
  # which flib makes outside the keg, in var/flib, the first time one of them is set
  # up (`flib schedule`, `flib menu`): a copy of Homebrew's real Python interpreter that
  # loads the framework through opt, signed ad hoc, so it survives upgrades of flib and
  # of Python. After an upgrade, only bring it up to date if it is there (a no-op when
  # it already is, e.g. for an update of flib alone). No LaunchAgent is touched.
  post_install_steps do
    # Bytecode, compiled once here (bottles never carry it), so that running flib
    # never writes __pycache__ into the keg.
    run "bin/python",
        base:           :libexec,
        args:           ["-I", "-m", "compileall", "-q", "-j", "0", "{{libexec}}/lib"],
        writable_paths: ["lib"],
        writable_base:  :libexec,
        must_succeed:   false # CI checks that running flib writes no bytecode
    if_path_exists "flib/pyvenv.cfg", base: :var do
      run "bin/python",
          base:           :libexec,
          args:           ["-I", "-B", "-c", "from file_librarian import scheduler; scheduler.prepare_interpreter()"],
          writable_paths: ["flib"],
          writable_base:  :var,
          must_succeed:   false
    end
  end

  def caveats
    notes = <<~EOS
      The MCP server is included: `flib mcp` lets Claude and other assistants
      search your library:
        https://github.com/luizpereiradev/file-librarian/blob/main/docs/mcp.md

      After `brew upgrade flib`, run:
        flib schedule --refresh
      It re-installs an existing daily run or watch mode and rebuilds the menu
      bar item; with neither, it does nothing. If macOS then stops the daily
      run from reading a folder, `flib schedule` checks and says what to allow.

      Before `brew uninstall flib`, run `flib menu --remove` and
      `flib schedule --remove`; afterwards, `rm -rf #{var}/flib` removes flib's
      interpreter. Your files, index and configuration stay.
    EOS
    if version.to_s.match?(/[a-z]/i)
      notes += <<~EOS

        This is #{version}, a pre-release of file-librarian.
      EOS
    end
    notes + <<~EOS

      Next: flib init, then flib simulate (shows what it would do, without
      moving anything; it classifies for real, so excerpts go to your provider).
    EOS
  end

  test do
    # Tags carry their own version from v0.1.0-rc2 on (0.1.0-rc2 is 0.1.0rc2 in
    # Python's spelling); v0.1.0-rc1 still said 0.1.0. Drop the exception with rc1.
    expected = if version.to_s == "0.1.0-rc1"
      "0.1.0"
    else
      version.to_s.delete("-")
    end
    assert_equal "flib #{expected}", shell_output("#{bin}/flib --version").strip
    system libexec/"bin/python", "-c", "import mcp, file_librarian.mcp_server"

    # A whole simulated run, offline: the fake provider files everything under the
    # last category, and nothing moves.
    downloads = testpath/"Downloads"
    downloads.mkpath
    notes = downloads/"notes.txt"
    notes.write "Meeting notes: plan the next release.\n"
    touch notes, mtime: Time.now - 3600 # files still changing are left for later
    config = testpath/"config.yaml"
    config.write <<~YAML
      inputs: ["#{downloads}"]
      provider: {name: fake, model: offline}
    YAML
    system bin/"flib", "check-config", "--config", config
    output = shell_output("#{bin}/flib simulate --config #{config}")
    assert_match %r{move +notes\.txt +-> +Other/}, output
    assert_match "1 would move", output
    assert_path_exists notes
    refute_path_exists downloads/"Organized"
  end
end
