# GENERATED CODE - DO NOT EDIT IN homebrew-racket.
# Source of truth: https://github.com/CutieDeng/package-racket
# Humans and LLM agents must change package-racket and regenerate; manual tap edits are not production-safe.

class RacketAT9 < Formula
  desc "Modern programming language in the Lisp/Scheme family"
  homepage "https://racket-lang.org/"
  url "https://github.com/CutieDeng/racket/releases/download/release-9.3.38/racket-minimal-9.3.38-src.tgz"
  version "9.3.38.1"
  sha256 "cb309fe5b5f843d62dde677b220048acaf96e64fafd9b13345ff676a4ac423fa"
  license any_of: ["MIT", "Apache-2.0"]

  livecheck do
    skip "Private Racket fork releases are managed manually"
  end

  bottle do
    root_url "https://github.com/CutieDeng/homebrew-racket/releases/download/release-9.3.38"
    rebuild 1
    sha256 arm64_golden_gate: "4ce9a4c3c2c03d8f51dee42c8c1abe2e6ca73c7815466be40791a6ab12541089"
    sha256 arm64_linux:       "2b3c59f3d0cdac3f77c185e049b59e21ccb96cdaa0e88afa6a1a882c53e9222f"
    sha256 x86_64_linux:      "19f9d0b0a4e33dc14f8d5ff99c96570be75dbd7b5bd6487857d2db4793e9bff0"
  end

  uses_from_macos "libffi"

  on_linux do
    depends_on "libedit"
    depends_on "ncurses"
    depends_on "zlib-ng-compat"
  end

  # arm64 Racket runs crypto+TLS on the in-tree rktcrypto engine and loads no
  # OpenSSL; Intel builds still carry it pending rktcrypto perf validation.
  on_intel do
    depends_on "openssl@3"
  end

  # These files are amended when packages are installed or removed.
  skip_clean "lib/racket/launchers.rktd", "lib/racket/mans.rktd"

  # The config names this keg's own directories, so it stays in the keg.
  # Under HOMEBREW_PREFIX/etc an upgrade keeps the old version's file and
  # the new racket would load the old keg's packages and compiled cache.
  def racket_config
    libexec/"racket/config.rktd"
  end

  def system_cache_root
    prefix/"var/cache/racket/compiled"
  end

  def install
    cd "src" do
      args = %W[
        --disable-debug
        --disable-dependency-tracking
        --enable-origtree=no
        --enable-sharezo
        --enable-macprefix
        --prefix=#{prefix}
        --mandir=#{man}
        --sysconfdir=#{libexec}
        --enable-useprefix
      ]

      if Hardware::CPU.intel?
        ENV["LDFLAGS"] = "-rpath #{formula_opt_lib("openssl@3")}"
        ENV["LDFLAGS"] = "-Wl,-rpath=#{formula_opt_lib("openssl@3")}" if OS.linux?
      end

      system "./configure", *args
      system "make"
      system "make", "install"

      if OS.mac? && Hardware::CPU.intel?
        openssl_opt_lib = formula_opt_lib("openssl@3")
        racket_libdir = lib/"racket"

        %w[libssl.3.dylib libcrypto.3.dylib].each do |dylib|
          path = racket_libdir/dylib
          path.unlink if path.exist?
        end

        ln_s openssl_opt_lib/"libssl.3.dylib",    racket_libdir/"libssl.3.dylib"
        ln_s openssl_opt_lib/"libcrypto.3.dylib", racket_libdir/"libcrypto.3.dylib"
      end
    end

    system bin/"raco", "setup", "--no-user", "--no-zo"

    config_entries = [
      "(default-scope . \"installation\")",
      "(compiled-file-cache-roots . (user system))",
      "(compiled-file-system-cache-root . \"#{system_cache_root}\")",
    ].join(" ")
    content = racket_config.read
    %w[
      default-scope
      compiled-file-cache-roots
      compiled-file-system-cache-root
    ].each do |key|
      content = content.gsub(/\s*\(#{Regexp.escape(key)}\s+\.\s+(?:"[^"]*"|\([^)]*\)|[^\s)]*)\)/, "")
    end
    raise "could not append Racket config entries" unless content.sub!(/\)\s*\z/, " #{config_entries})\n")

    racket_config.atomic_write content

    # Bottles and source builds alike populate the system compiled cache and
    # prune ordinary compiled directories here: Homebrew rejects
    # `post_install` (FormulaAudit/InstallSteps) and its step DSL cannot
    # express the globbing and filtered removal below. The steps are inline
    # because Homebrew/SingleUseMethod rejects single-caller helpers.
    system_cache_root.mkpath
    with_setup_bootstrap_config do |config_dir|
      system bin/"racket", "-U", "-G", config_dir.to_s, "-N", "raco", "-l-", "raco", "setup",
             "--system", "--no-user", "--reset-cache", "-D", "--no-pkg-deps", "--no-launcher"
    end

    preserved_root = system_cache_root.cleanpath
    Dir["#{prefix}/**/compiled"].sort_by(&:length).reverse_each do |dir|
      path = Pathname(dir).cleanpath
      next if path == preserved_root
      next if path.to_s.start_with?("#{preserved_root}/") || preserved_root.to_s.start_with?("#{path}/")
      next if dir.end_with?("/info-domain/compiled")

      rm_r dir
    end
  end

  def with_setup_bootstrap_config
    require "tmpdir"

    Dir.mktmpdir("racket-setup-bootstrap-config") do |dir|
      config_dir = Pathname(dir)
      content = racket_config.read.gsub(/\s*\(compiled-file-cache-roots\s+\.\s+\([^)]*\)\)/, "")
      unless content.include?("compiled-file-system-cache-root")
        raise "could not prepare Racket setup bootstrap config"
      end

      (config_dir/"config.rktd").write content
      yield config_dir
    end
  end

  def caveats
    <<~EOS
      This formula is intended to provide the active Homebrew `racket` and
      `raco` commands.

      If an official Racket formula or cask is already installed, remove it
      before installing this formula:
        brew uninstall minimal-racket
        brew uninstall --cask racket

      The installation scope lives in this version's keg. After an upgrade,
      install or link your own installation-scope packages again with
        raco pkg install --scope installation ...
      and repeat any `raco pkg config -i --set` settings.

      The Racket config is #{racket_config}. A
      #{HOMEBREW_PREFIX}/etc/racket directory left by an older version
      is not read and can be removed.
    EOS
  end

  test do
    require "pty"
    require "timeout"

    assert_match "9.3.38", shell_output("#{bin}/racket -e '(displayln (version))'")
    config_dir = shell_output("#{bin}/racket -l racket/base -l setup/dirs -e '(display (find-config-dir))'")
    assert_equal (libexec/"racket").to_s, File.expand_path(config_dir)
    output = shell_output("#{bin}/racket -e '(require racket/pvector) (displayln (pvector->list (pvector 1 2 3)))'")
    assert_match "(1 2 3)", output
    system_cache_roots = [
      prefix/"var/cache/racket/compiled#{share}/racket/collects",
      prefix/"var/cache/racket/compiled#{share}/racket/pkgs",
    ]
    system_cache_roots.each do |root|
      refute_empty Dir["#{root}/**/compiled/*.zo"], "system compiled cache is empty: #{root}"
    end

    empty_home = testpath/"empty-home"
    empty_home.mkpath
    output = shell_output(
      "HOME=#{empty_home} #{bin}/racket " \
      "-e '(require racket/list racket/match racket/file) (displayln \"brew-empty-home-ok\")'",
    )
    assert_match "brew-empty-home-ok", output

    interactive_packages = testpath/"interactive-packages.rkt"
    interactive_packages.write <<~RACKET
      #lang racket/base
      (for ([p '(("main.rkt" "xrepl")
                 ("main.rkt" "expeditor")
                 ("pread.rkt" "readline"))])
        (unless (collection-file-path (car p) (cadr p) #:fail (lambda _ #f))
          (error (cadr p) "collection missing")))
      (displayln "interactive-packages-ok")
    RACKET
    output = shell_output("#{bin}/racket #{interactive_packages}")
    assert_match "interactive-packages-ok", output

    output = shell_output("printf '1\\n' | #{bin}/racket")
    assert_match "Welcome to Racket v9.3.38 [cs].", output
    assert_match(/^> 1$/, output)

    output = shell_output("printf 'f\"hi\"\\n' | #{bin}/racket")
    assert_match(/^> "hi"$/, output)

    pty_output = +""
    read_available = lambda do |reader, timeout|
      loop do
        pty_output << Timeout.timeout(timeout) { reader.readpartial(4096) }
        timeout = 0.1
      end
    rescue Timeout::Error, EOFError
      pty_output
    end
    read_until_result = lambda do |reader|
      loop do
        pty_output << Timeout.timeout(0.5) { reader.readpartial(4096) }
        break if pty_output.include?("#t")
      end
    rescue Timeout::Error, EOFError
      pty_output
    end
    Timeout.timeout(5) do
      PTY.spawn({ "TERM" => "xterm-256color" }, "#{bin}/racket") do |r, w, pid|
        read_available.call(r, 0.5)
        w.write "\n"
        read_available.call(r, 0.5)
        w.puts "(= 1 1)"
        read_until_result.call(r)
        w.write "\x04"
        Process.kill("KILL", pid)
        Process.detach(pid)
      end
    end
    assert_match "Welcome to Racket v9.3.38 [cs].", pty_output
    assert_match "\n#t", pty_output
    refute_match(/no readline support/, pty_output)
    assert !pty_output.match?(/> \r?\n\(/), "empty input fell back to the plain REPL reader"

    assert_match '(default-scope . "installation")', racket_config.read

    output = shell_output("#{bin}/racket -e '(require openssl) (displayln ssl-available?)'")
    assert_match "#t", output

    output = shell_output("#{bin}/racket -e '(require racket/random/generator) (displayln rktrandom-available?)'")
    assert_match "#t", output

    # TLS runs on the in-tree rktcrypto engine: requiring openssl must not
    # pull an OpenSSL shared library into the process on any architecture.
    # (Apple system frameworks transitively load /usr/lib/libssl.*, so on
    # macOS only Homebrew's OpenSSL counts as a violation.)
    if OS.mac?
      output = shell_output("DYLD_PRINT_LIBRARIES=1 #{bin}/racket -e '(require openssl)' 2>&1")
      refute_match(%r{openssl@3/.*/lib(ssl|crypto)}, output)
    else
      output = shell_output("LD_DEBUG=libs #{bin}/racket -e '(require openssl)' 2>&1")
      refute_match(/libssl|libcrypto/, output)
    end
  end
end
