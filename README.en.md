# Clareira

[Português](README.md) · **English**

**Monitor and maintain your Mac in English or Portuguese.** Clareira is an independent SwiftUI app that uses the [Mole CLI](https://github.com/tw93/Mole). The official Mole desktop app is available at [mole.fit](https://mole.fit/).

[![Download Clareira 0.5.4 for Apple Silicon (.dmg)](https://img.shields.io/badge/Download_Clareira_0.5.4-DMG-0A6552?style=for-the-badge&logo=apple&logoColor=white)](https://github.com/Rodriguinaraujo/Clareira/releases/download/v0.5.4/Clareira-0.5.4-arm64.dmg)

**Apple Silicon (ARM64) · macOS 14 or later** · [Release notes](https://github.com/Rodriguinaraujo/Clareira/releases/tag/v0.5.4) · [SHA-256](https://github.com/Rodriguinaraujo/Clareira/releases/download/v0.5.4/Clareira-0.5.4-arm64.dmg.sha256)

[User guide (PT)](docs/GUIA.md) · [How it works (PT)](docs/PROJETO.md) · [Credits and sources (PT)](CREDITOS.md) · [GPL-3.0 license](LICENSE)

| Overview | Menu bar monitor |
| :---: | :---: |
| [![Overview](docs/images/overview-en.png)](docs/images/overview-en.png) | [![Menu bar monitor](docs/images/monitor-en.png)](docs/images/monitor-en.png) |

## Getting started

If you are updating, switch fan control to **Auto** and quit the previous version first. Open the [disk image](https://github.com/Rodriguinaraujo/Clareira/releases/download/v0.5.4/Clareira-0.5.4-arm64.dmg), drag **Clareira** to **Applications**, eject the disk image, and open the installed copy.

The app is signed ad hoc. Apple has not notarized it, so macOS may prevent it from opening.

### In-app updates (0.5.3 and later)

Version 0.5.2 requires one last manual upgrade. Starting with 0.5.3, Clareira checks GitHub for stable releases at launch and every 24 hours. A dot appears beside **Updates** when a newer version is available. You can disable automatic checks or select **Check now**. Choose **Update Clareira…** to review and install a signed release with [Sparkle](https://sparkle-project.org/). Switch the fan to **Auto** before restarting.

### Language

Use the globe menu at the bottom of the sidebar. **Automatic** selects Portuguese if your Mac’s primary language is any variant of Portuguese. Otherwise, it selects English. Choose **English** or **Portuguese** to save a preference across sessions. If the interface opens in Portuguese, choose **Inglês** to switch to English.

### First launch

1. Clareira looks for Mole on your Mac and checks its version.
2. If Homebrew is available but Mole is missing, choose **Install Mole** to approve the command `brew install mole`.
3. If Homebrew is missing, choose **Get Homebrew** and follow the [official instructions](https://brew.sh/). Return to Clareira to continue.
4. You can also choose **Locate Mole…** or **Not now**. Open **Updates** to resume later.

## Features

| Area | What you can do |
| --- | --- |
| Overview | Check CPU, memory, and storage usage. |
| Menu bar | Click the leaf icon or press ⌘⇧M while Clareira is active to see charts, battery, network traffic, and processes. |
| Disk analysis | Browse folders, find large files, and reveal items in Finder. |
| Cleanup | Review categories and files before moving selected items to the Trash. |
| Uninstaller | Review an application and its associated files separately. |
| Optimization | Simulate tasks, review their effects, and confirm only the ones you want to run. |
| Installers | Filter packages by age and review their sizes and locations. |
| History | Review cleanup dates, original paths, total size moved to the Trash, and space freed. |
| Updates | Update Mole, check for new Clareira releases, and open a local DMG. |

**Before cleaning**, review the selected paths. Items in the Trash still use disk space until you empty it. Some optimization tasks permanently delete data and display a separate warning.

Optional manual fan control is limited to the single-fan M1 MacBook Pro (`MacBookPro17,1`). Review the [service installation and removal guide (PT)](docs/GUIA.md#ventoinha) before authorizing the system helper.

### Fan control in 0.5.4

If you already use manual fan control, choose **Window → Install or repair fan control…** and authorize the migration once. On subsequent official releases with the same helper, the first fan command automatically downloads and verifies `ClareiraFan.sig` from GitHub. Clareira caches the signature for offline use. If verification fails, connect to the internet and try again. Replacing the helper or reinstalling the service requires authorization.

## Development

Install the Xcode Command Line Tools with Swift 6 or later. From the repository root, build and open the app.

```sh
./Scripts/build-app.sh
open dist/Clareira.app
```

To test first launch, check translations, and build the installer, run the following commands.

```sh
./Scripts/test.sh
./Scripts/build-dmg.sh
```

The tests simulate dependency availability and check language selection and placeholders in translated strings. The second command creates a versioned app, disk image, and SHA-256 checksum file in `dist/`. See the [technical documentation (PT)](docs/PROJETO.md) for the architecture, local data storage, and integration limits.

## Credits

Clareira uses [Mole by tw93 and contributors](https://github.com/tw93/Mole), installed separately. The integration was tested with Mole 1.77.0. Thanks to the Mole community for making the CLI available under the [GPL-3.0 license](https://github.com/tw93/Mole/blob/main/LICENSE). See [credits and references (PT)](CREDITOS.md).
