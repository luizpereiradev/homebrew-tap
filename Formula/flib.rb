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

  depends_on "uv" => :build
  depends_on :macos
  depends_on "python@3.15"

  # The Python packages come from the uv.lock inside the tarball above, the same way
  # scripts/install.sh installs them: every version pinned and every file checked
  # against its sha256. uv downloads them from PyPI while building, so the build
  # needs the network; post-install and the test never do.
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

    # Exactly the locked versions, with their hashes, including the `mcp` extra.
    system "uv", "export", "--frozen", "--no-dev", "--no-emit-project", "--extra", "mcp",
           "--no-header", "--output-file", "locked.txt"
    system "uv", "pip", "install", "--python", python, "--require-hashes",
           "--requirements", "locked.txt"
    # flib itself, from this tarball, and nothing more.
    system "uv", "pip", "install", "--python", python, "--no-deps", "."
    system "uv", "pip", "check", "--python", python

    bin.install_symlink libexec/"bin/flib"
  end

  # flib-python: flib's own copy of the interpreter, which its daily run, watch mode
  # and menu bar item run (macOS grants folder access to it alone; see
  # `flib schedule`). Made after Homebrew has finished with the keg, so it is byte for
  # byte the interpreter flib runs on, and remade by every upgrade, so an agent naming
  # it through the opt path finds it. No LaunchAgent is touched.
  post_install_steps do
    copy "bin/python", "bin/flib-python", source_base: :libexec, target_base: :libexec
    set_permissions "bin/flib-python", "0755", base: :libexec, recursive: false
  end

  def caveats
    notes = <<~EOS
      The MCP server is included: `flib mcp` lets Claude and other assistants
      search your library:
        https://github.com/luizpereiradev/file-librarian/blob/main/docs/mcp.md

      First steps:
        flib init       # a few questions and a trial on copies of your files
        flib simulate   # shows what it would do, without moving anything

      After `brew upgrade flib`, run:
        flib schedule --refresh
      It re-installs an existing daily run or watch mode and rebuilds the menu
      bar item; with neither, it does nothing. If macOS then stops the daily
      run from reading a folder, `flib schedule` checks and says what to allow.

      Before `brew uninstall flib`, run `flib menu --remove` and
      `flib schedule --remove`. Your files, index and configuration stay.
    EOS
    if version.to_s.match?(/[a-z]/i)
      notes += <<~EOS

        This is #{version}, a pre-release of file-librarian.
      EOS
    end
    notes
  end

  test do
    assert_match "flib #{version.major_minor_patch}", shell_output("#{bin}/flib --version")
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
