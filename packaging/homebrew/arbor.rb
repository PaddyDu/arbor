# Homebrew cask for Arbor (synced automatically to iebb/homebrew-tap on each release).
#   brew install --cask iebb/tap/arbor
cask "arbor" do
  version "0.5.0"
  sha256 "d4bbbf8e6b33c76beca7ac3acc39c00ec463648d27d580f13825d570fc5875a5"

  url "https://github.com/iebb/arbor/releases/download/v#{version}/Arbor-#{version}.zip"
  name "Arbor"
  desc "Native Windows 11 File Explorer for macOS"
  homepage "https://arbor.ieb.app"

  livecheck do
    url :url
    strategy :github_latest
  end

  auto_updates true
  depends_on macos: ">= :sonoma"

  app "Arbor.app"

  zap trash: [
    "~/Library/Application Support/Arbor",
    "~/Library/Caches/io.github.iebb.arbor",
    "~/Library/Containers/io.github.iebb.arbor",
    "~/Library/Preferences/io.github.iebb.arbor.plist",
  ]
end
