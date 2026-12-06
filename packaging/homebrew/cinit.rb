# Homebrew formula. Publish it in a tap repository (e.g. 0xzeroware/homebrew-tap)
# after tagging a release, and replace sha256 with:
#   curl -fsSL https://github.com/0xzeroware/cinit/archive/refs/tags/v0.1.0.tar.gz | shasum -a 256
# Generated projects need GNU make 3.82+ (installed as `gmake` by the make formula).
class Cinit < Formula
  desc "Scaffold C/C++ projects that build without writing a Makefile"
  homepage "https://github.com/0xzeroware/cinit"
  url "https://github.com/0xzeroware/cinit/archive/refs/tags/v0.1.0.tar.gz"
  sha256 "REPLACE_WITH_RELEASE_TARBALL_SHA256"
  license "MIT"

  depends_on "bash"
  depends_on "make"

  def install
    bin.install "cinit"
    bash_completion.install "completions/cinit.bash" => "cinit"
    zsh_completion.install "completions/_cinit"
  end

  test do
    assert_match version.to_s, shell_output("#{bin}/cinit --version")
  end
end
