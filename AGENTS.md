# ShotFinish

## Project context

- `ShotFinish` is the working name for a native macOS menu bar app. The first release is in English and covers a single workflow: capture a rectangular area, open a styled preview, and copy or save a PNG. A user who accepts the default styling can copy immediately.
- The supplied `shotfinish-implementation-plan.md` contains the detailed product scope, phase exit criteria, and acceptance checks. It and the two SVG source files were supplied from `~/Desktop/`.
- The plan identifies `project/PopupTest.xcodeproj` and `project/PopupTest/PopupTestApp.swift` as the starting prototype. They were absent when this file was written. Verify the available Xcode project and scheme before selecting a starting point. If the prototype is supplied, use it as the starting point and retire its demo alert from the product build.
- Use Xcode, Swift 6, SwiftUI, and AppKit. macOS 14.0 is the planned minimum. Use a shared product scheme. Keep video, scrolling and multi-display capture, cloud features, saved project history, and other export formats outside the first release.

## Implementation priorities

1. Establish a buildable product target, then prove permission handling and a still capture on a real Mac.
2. Route **Capture Area** and the configurable global shortcut through one capture coordinator. Keep the menu command available if shortcut registration fails. Control–Shift–5 is the proposed default. Launch idle as a menu bar utility using `LSUIElement`.
3. Connect the selection to an editor and make **Copy Image** and **Save as PNG…** work through the actual capture flow. Support solid and gradient backgrounds, padding, corner radius, and shadow. Start with the Mist gradient, 48 px padding per edge, a 12 px image radius, and a soft shadow.
4. Add editable arrow and text annotations, Undo and Redo, independent editor windows, and the final artwork. Confirm before discarding changed sessions on window close or Quit. Use the last successfully exported state when determining whether a session has changed.

## Capture, editing, and output

- Check screen capture permission on an explicit capture request. Keep permission handling separate from the capture service. After denial or revocation, offer a route to System Settings and let the user retry from the menu or shortcut. Return to idle on cancellation or failure.
- Use ScreenCaptureKit for one full-resolution display still, then present an AppKit selection overlay on that display. Resolve the display from the pointer for the shortcut and from the menu's display for the menu command. Take the still after the menu dismisses and before the overlay appears. Exclude the pointer and, where supported, ShotFinish windows from the capture.
- Keep display-to-pixel conversion in a pure function. Handle reversed drags, mixed display scales, and negative display origins. Clamp to the display and round outward to source pixel boundaries. Clean up the overlay and temporary still on Escape, capture failure, or a display configuration change.
- Keep the cropped source immutable and annotations positioned relative to it. Use one composition renderer for the fitted preview, clipboard PNG, and saved PNG. Render output at the original crop resolution with padding measured in output pixels. Use a consistent SDR color space such as sRGB.
- Keep captures and annotations in memory for the lifetime of the selection or editor session. Persist only app preferences such as the shortcut. Keep screenshot pixels and annotation text out of diagnostic logs. Capture, editing, and export work offline. Update the clipboard or write a file only on explicit user action.

## Brand assets

- Use the supplied `layered-screens-app-icon.svg` as the source for the Xcode app icon catalog. It uses graphite `#202528` and lime `#E3F859`.
- Use the supplied `layered-screens-logo.svg` as the source for a monochrome menu bar template image so macOS can tint it. Preserve its transparent exterior and pointer cutout. Verify that the cutout and the gap between frames read at Retina menu bar size in light and dark appearances.

## Verification and release

- Once the product scheme exists, run it on **My Mac** in Xcode and run its test plan. Use Swift Testing for geometry, dimensions, and state. Use XCTest and XCUIAutomation for repeatable editor or window flows with synthetic images.
- Verify permissions, shortcut conflicts, capture from another app and a full-screen Space, Retina and external displays, cancellation, and recovery on real hardware. Check that editor sessions stay independent and that saved and pasted PNGs match the preview in composition and output dimensions.
- Confirm the public name, release bundle identifier, signing ownership, and supported macOS versions and architectures before preparing an external release. Verify on Intel hardware before claiming Intel support.
- For an authorized direct release, use Developer ID signing and Hardened Runtime, notarize the archived app, and package it as a ZIP. Test the exact ZIP on a second Mac through launch, permission, capture, edit, copy, and save.
