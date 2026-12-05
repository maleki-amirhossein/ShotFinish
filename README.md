# ShotFinish

Capture a region of one Mac display, style it, add arrows and text, and copy or save a PNG. Editing is local. Each capture opens a separate window. Closing it ends the editable session, even after exporting a PNG.

## Run from source

1. Unzip the source on a Mac with Xcode 16.2 and the macOS SDK. The project targets macOS 14 or later. See [validation results](VALIDATION.md) for hardware actually tested.
2. Open `ShotFinish.xcodeproj`, select **ShotFinish → My Mac**, and press **⌘R**. The overlapping screens icon appears in the menu bar. No Dock window opens at launch.
3. Choose **Capture Area** or press **⌃⇧5**. On first use, choose **Continue**. In **System Settings → Privacy & Security → Screen & System Audio Recording** (Screen Recording on some versions), enable ShotFinish if you want to allow capture. Reopen the app if requested, then trigger capture again.
4. If access stops working after a local rebuild, quit ShotFinish, remove its stale permission entry, and add the current app from Xcode’s Products folder. Relaunch and retry. If the shortcut conflicts, use the menu and choose **Settings…** to record another.

## Edit and export

Drag in either direction on one display. Escape cancels. Use **Arrow** and drag, or choose **Text** and click. With **Select**, drag objects or arrow endpoints. Select a label to change its text. Use **⌘Z** and **⇧⌘Z** for undo and redo.

**Copy Image** replaces the clipboard. **Save as PNG…** writes a flattened image at the original crop resolution plus padding. Copying or saving marks that version as delivered. Keep a file if you need a permanent copy.

## Test and archive

Save work and quit any running copy first. **⌘U** runs the shared scheme's logic and interface tests. The interface tests launch the Debug app with synthetic images and close its test windows. They need an unlocked graphical session and Xcode UI testing access. They do not require screen capture permission. Keep the Mac idle during those tests.

Choose **Product → Archive** for a local Release archive in Organizer. The project uses local ad hoc signing. This archive is for development on this Mac. For another developer, share the source and build on their Mac. Do not distribute the local app as a signed installer. See the [release checklist](VALIDATION.md) before external distribution.
