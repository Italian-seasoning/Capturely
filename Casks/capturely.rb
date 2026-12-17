cask "capturely" do
  version "0.1.4"
  sha256 "9ced66a66524f5cbc84189d0753475eb7bf93d8d91c3410c8ee0f2874b48e583"

  url "https://github.com/Italian-seasoning/Capturely/releases/download/v#{version}/Capturely-#{version}-macOS.zip"
  name "Capturely"
  desc "Native game replay capture and clip review"
  homepage "https://github.com/Italian-seasoning/Capturely"

  auto_updates true
  depends_on arch: :arm64
  depends_on macos: :tahoe

  app "Capturely.app"

  caveats <<~EOS
    Capturely is a preview release and is not Apple-notarized.
    Homebrew verifies the pinned SHA-256; macOS Gatekeeper checks remain enabled.
    If macOS blocks the first launch, review it in System Settings > Privacy & Security.
    Screen Recording access is required for capture.
  EOS
end
