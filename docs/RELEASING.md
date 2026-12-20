# Build and distribute with Xcode

Open `MacTV.xcodeproj` and choose your developer team for both MacTV and the MacTVCEC helper. The project enables Hardened Runtime and embeds the helper using Xcode’s Copy Files phase with Code Sign On Copy.

```sh
xcodebuild -project MacTV.xcodeproj -scheme MacTV \
  -configuration Release -archivePath build/MacTV.xcarchive \
  DEVELOPMENT_TEAM=YOUR_TEAM_ID -allowProvisioningUpdates archive
```

Alternatively, choose Product → Archive in Xcode. Select the archive in Organizer, choose Direct Distribution with Developer ID, and submit it to Apple for notarization. Wait for approval before exporting the final app.

**Public distribution requires Developer ID signing and successful notarization.** Apple Development signing is for development. After uploading, check the notarization result separately. Run these checks before release.

```sh
codesign --verify --deep --strict 'MacTV.app'
xcrun stapler validate 'MacTV.app'
spctl --assess --type execute --verbose=2 'MacTV.app'
ditto -c -k --keepParent 'MacTV.app' MacTV-macOS-arm64.zip
shasum -a 256 MacTV-macOS-arm64.zip
```

Notarization covers Apple’s security checks only. Mac App Store review and TV compatibility testing are separate. Keep signing certificates, private keys, account credentials, and local export settings out of the repository.

## Update downloads and Homebrew

After each release, update the version and package filename in the `README.md` download link so the button opens the installer directly.

Update `version` and `sha256` in `Casks/mactv.rb` in [pengchujin/homebrew-tap](https://github.com/pengchujin/homebrew-tap). Calculate the checksum from the public release download, then verify the cask.

```sh
brew audit --cask pengchujin/tap/mactv
brew fetch --cask pengchujin/tap/mactv
brew install --cask pengchujin/tap/mactv
```

If you installed the identical app manually, add `--adopt` to let Homebrew manage it. Avoid using `--force` to overwrite an unknown version.
