# Clareira

[Português](README.md) · **English**

**Monitor and maintain your Mac in English or Portuguese.** Clareira is an independent SwiftUI app that uses the [Mole CLI](https://github.com/tw93/Mole). The official Mole desktop app is available at [mole.fit](https://mole.fit/).

[![Download Clareira 0.5.2 for Apple Silicon (.dmg)](https://img.shields.io/badge/Download_Clareira_0.5.2-DMG-0A6552?style=for-the-badge&logo=apple&logoColor=white)](https://github.com/Rodriguinaraujo/Clareira/releases/download/v0.5.2/Clareira-0.5.2-arm64.dmg)

**Apple Silicon (ARM64) · macOS 14 or later** · [Release notes](https://github.com/Rodriguinaraujo/Clareira/releases/tag/v0.5.2) · [SHA-256](https://github.com/Rodriguinaraujo/Clareira/releases/download/v0.5.2/Clareira-0.5.2-arm64.dmg.sha256)

[User guide (PT)](docs/GUIA.md) · [How it works (PT)](docs/PROJETO.md) · [Credits and sources (PT)](CREDITOS.md) · [GPL-3.0 license](LICENSE)

## Getting started

If you are updating, switch fan control to **Auto** and quit the previous version first. Open the [disk image](https://github.com/Rodriguinaraujo/Clareira/releases/download/v0.5.2/Clareira-0.5.2-arm64.dmg), drag **Clareira** to **Applications**, eject the disk image, and open the installed copy.

The app is signed ad hoc. Apple has not notarized it, so macOS may prevent it from opening.

### Language

In version 0.5.2, use the globe menu at the bottom of the sidebar. **Automatic** selects Portuguese if your Mac’s primary language is any variant of Portuguese. Otherwise, it selects English. Choose **English** or **Portuguese** to save a preference across sessions. If the interface opens in Portuguese, choose **Inglês** to switch to English.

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
| Updates | Check your installation, update Mole, and open a local Clareira disk image. |

**Before cleaning**, review the selected paths. Items in the Trash still use disk space until you empty it. Some optimization tasks permanently delete data and display a separate warning.

Optional manual fan control is limited to the single-fan M1 MacBook Pro (`MacBookPro17,1`). Review the [service installation and removal guide (PT)](docs/GUIA.md#ventoinha) before authorizing the system helper. After an update, the new signature may require you to authorize the service again from the **Window** menu.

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
