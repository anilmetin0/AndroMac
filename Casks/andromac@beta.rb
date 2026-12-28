# The newest build there is: the beta release, which every push to main re-creates and every
# stable release refreshes with its own build. The file name never changes, so there is no
# version to follow; the app updates itself from the beta channel after the install.
#
#   brew tap anilmetin0/andromac https://github.com/anilmetin0/AndroMac
#   brew trust anilmetin0/andromac
#   brew install --cask andromac@beta
cask "andromac@beta" do
  version :latest
  sha256 :no_check

  url "https://github.com/anilmetin0/AndroMac/releases/download/beta/AndroMac-beta-macOS-arm64.dmg"
  name "AndroMac Beta"
  desc "Beta build of AndroMac, the Android phone companion"
  homepage "https://andromac.dev/"

  auto_updates true
  conflicts_with cask: "andromac"
  depends_on arch: :arm64
  depends_on macos: :sonoma

  app "AndroMac.app"

  uninstall quit: "dev.andromac"

  zap trash: [
    "~/Library/Application Support/AndroMac",
    "~/Library/Group Containers/4FHPU4QAXA.dev.andromac",
    "~/Library/Logs/AndroMac",
    "~/Library/Preferences/dev.andromac.plist",
  ]
end
