# ShotFinish

Capture a region of one Mac display, style it, add arrows and text, and copy or save a PNG. Editing is local. Each capture opens a separate window. Closing it ends the editable session, even after exporting a PNG.

## Use the local beta

Open **ShotFinish** in your home Applications folder. Look for the overlapping screens in the menu bar and press **⌃⇧5**. Keep only one copy running so the installed app and Xcode do not compete for the shortcut. The app stays available when you close the last editor. Choose **Quit ShotFinish** from its menu to exit.

The local ZIP is intended for the Mac that built it. To reinstall, quit ShotFinish, verify the ZIP against the accompanying checksum with `shasum -a 256 -c SHA256SUMS`, unzip it, and move the app to `~/Applications`. If macOS requests screen access, follow the permission steps below. For another Mac, build from source until a Developer ID signed and notarized package is available.

## Run from source

1. Unzip the source on a Mac with Xcode 16.2 and the macOS SDK. The project targets macOS 14 or later. See [validation results](VALIDATION.md) for hardware actually tested.
2. Open `ShotFinish.xcodeproj`, select **ShotFinish → My Mac**, and press **⌘R**. The overlapping screens icon appears in the menu bar. No Dock window opens at launch.
3. Choose **Capture Area** or press **⌃⇧5**. On first use, choose **Continue**. In **System Settings → Privacy & Security → Screen & System Audio Recording** (Screen Recording on some versions), enable ShotFinish if you want to allow capture. Reopen the app if requested, then trigger capture again.
4. If access stops working after a local rebuild, quit ShotFinish, remove its stale permission entry, and add the current app from Xcode’s Products folder. Relaunch and retry. If the shortcut conflicts, use the menu and choose **Settings…** to record another.

## Edit and export

Drag in either direction on one display. Escape cancels. Use **Arrow** and drag, or choose **Text** and click. With **Select**, drag objects or arrow endpoints. Select a label to change its text. Use **⌘Z** and **⇧⌘Z** for undo and redo.

The inspector offers nine backgrounds, including six gradients. Adjust padding, corner radius and shadow in **Frame**. Choose **Reset Background and Frame** to restore Mist, 48 px padding, 12 px corners and 25% shadow.

Choose a tool to set its style before drawing, or select an existing annotation to restyle it.

- **Arrow** offers eight colors, thickness from 2 to 20 px and an optional second arrowhead.
- **Text** offers the same colors, sizes from 12 to 96 px, bold and an optional contrasting label background. Long labels scale down to fit the capture.
- **Reset** beside the tool name restores that tool’s original style.

New captures remember styling changes across launches. Existing windows keep their own edits. The original capture and editable annotations stay in memory for that session.

**Copy Image** replaces the clipboard. **Save as PNG…** writes a flattened image at the original crop resolution plus padding. Copying or saving marks that version as delivered. Keep a file if you need a permanent copy.

## Export history

Open **Export History…** from the ShotFinish menu and turn on **Keep Export History**. ShotFinish keeps a local copy of each PNG you successfully copy or save, up to 50. Select an entry to preview, copy, save, or delete it. **Clear History…** removes the history copies. Turning history off pauses collection and keeps the existing entries available.

## Test and archive

Save work and quit any running copy first. **⌘U** runs the shared scheme's logic and interface tests. The interface tests launch the Debug app with synthetic images and close its test windows. They need an unlocked graphical session and Xcode UI testing access. They do not require screen capture permission. Keep the Mac idle during those tests.

Choose **Product → Archive** for a local Release archive in Organizer. The project uses local ad hoc signing. This archive is for development on this Mac. For another developer, share the source and build on their Mac. Do not distribute the local app as a signed installer. See the [release checklist](VALIDATION.md) before external distribution.

To reproduce the local package, run `./Scripts/package-local.sh Handoff/MyBuild` from the repository root with a fresh output folder. The script archives Release, checks the signature, creates the ZIP, extracts and compares it with the archive, and writes a SHA-256 checksum. It does not install the app or upload anything.
