# ShotFinish local validation

## Export History

On 8 December 2026, 22 logic tests and the Export History interface test passed on Apple silicon with macOS 15.0 and Xcode 16.2. The interface test enabled history from the status menu, copied a synthetic image to an isolated pasteboard, relaunched ShotFinish, copied the same PNG from history, and cleared the entries. Logic tests covered both export destinations, file equality, the 50-image limit, deletion, and storage failure. The local Release build passed strict signature verification.

The four existing editor interface tests failed at the same keyboard-driven steps in this run and in a fresh build of the Phase 7 source package.

## Phase 7 local beta

On 5 December 2026, Xcode 16.2 passed 24 tests on Apple silicon with macOS 15.0. There were 20 logic and integration tests, four interface tests, zero failures and zero skips. The tests ran with a separate app identifier. They used synthetic images and a private pasteboard for repeatability.

- The clipboard PNG matched the saved file byte for byte with styled annotations. An invalid destination preserved the unsaved state. A successful export cleared it, and undoing a subsequent edit returned to the delivered state.
- Preview resolution now follows the fitted image size and display scale in 256-pixel steps, capped at 2048 px and the original output size. Export dimensions remain independent of the window.
- Clicking in the padding or clicking without dragging leaves the arrow tool ready for another attempt. Selecting an arrow at the edge without dragging no longer shifts it.

The Release archive produced version 0.1.0, build 2. The local ZIP passed its checksum check. The installed app matched the archive and passed strict signature verification. It has Hardened Runtime and both arm64 and x86_64 slices. It is ad hoc signed for local use. Intel execution, second-Mac installation, Developer ID signing and notarization remain outstanding.

### Installed app checks

The Debug and installed copies initially competed for the same shortcut and macOS associated screen access with the Debug build. Quitting both, resetting ShotFinish’s grant, and requesting permission directly from the installed app resolved this. Keep one copy running.

With only the installed app running, a reversed drag captured 324 × 418 pixels. The editor applied Tide, a yellow 7 px arrow and green text. Undo and Redo restored the label color. Save and Copy produced the expected composition without selection handles. Preview’s clipboard image visually matched the 420 × 514 sRGB file, including 48 px padding per side.

After a full quit and relaunch, a new capture inherited Tide, the yellow 7 px arrow style and green text. Undo and Redo started disabled. The reset controls restored the original Mist, red arrow and white text defaults. The local example is in the Phase 7 handoff folder.

## Phase 6 editor

On 5 December 2026, all 22 tests passed on the Apple silicon Mac running macOS 15.0 with Xcode 16.2. This included 18 logic tests and four UI tests, with zero skips. The Release build passed local signature verification and contains arm64 and x86_64 slices. The Phase 6 run used an isolated app identifier. Live screen capture and clipboard export were not repeated in that run.

The shared scheme exercises the editor with synthetic images and isolated preferences. The tests cover all nine backgrounds, annotation rendering and hit areas, text resizing near an edge, grouped arrow edits, independent windows and settings across a process restart. The UI test for editable text retains a screenshot named **Styled editor** in the Xcode result bundle.

For a live check, capture a region with **⌃⇧5**. Change the background and frame. Draw two arrows, change the thickness and color of one, and toggle its second arrowhead. Add a label, resize it, change its weight and switch its background off. Undo and redo the changes. Compare **Copy Image** in Preview with **Save as PNG…**. Reopen ShotFinish and capture again. The new image should inherit formatting and start with no annotations or undo history. Reset each tool and the frame to restore the original defaults.

## Phase 5 handoff record

The archive, source ZIP and 17-test results described below belong to Phase 5. Build the current checkout to try Phase 6.

Test host on 5 December 2026 was Apple silicon running macOS 15.0 with Xcode 16.2. This handoff is for development. No Developer ID signing, notarization, upload, or second-Mac installation was performed.

## Automated checks

All 17 tests passed with zero skips in a clean extraction of the source package. The test run used an isolated bundle identifier to preserve an open local editing session. The Release archive keeps the normal project identifier.

Run **Product → Test** on **My Mac**. The shared scheme includes both test targets. For logic tests alone, use the command below from the project root.

```sh
xcodebuild -project ShotFinish.xcodeproj -scheme ShotFinish -destination 'platform=macOS' -only-testing:ShotFinishTests test
```

- Passed 14 Swift Testing cases covering selection coordinates, clamping, reversed Retina drags, empty rectangles, preview and PNG pixels, styles, annotations, grouped history, and window isolation.
- The cancellation regression test verifies that dismissing the selection drops the full image even if AppKit retains the view. A second cancellation has no effect.
- An invalid file destination fails without modifying the blocking file. Retrying in a writable directory succeeds. A synthetic 3840 × 2160 capture renders a bounded preview and a 3936 × 2256 PNG with default padding.
- A real Carbon shortcut conflict preserves the last working shortcut. A fresh shortcut manager reloads the binding from an isolated preferences suite.
- Three UI tests exercise arrow placement, text editing, deletion, separate editors, Undo and Redo, close confirmation, discard, and save cancellation using a Debug-only synthetic image.

## Local checks

Earlier live checks on this Mac covered the cross-app capture shortcut, drag selection, moving and reshaping arrows, editing and deleting labels, keyboard and toolbar history, resizing, window independence, close and quit warnings, and matching clipboard and file output in Preview. Finder displayed the supplied icon. The template mark was checked against light and dark backgrounds at simulated Retina size.

Phase 5 live checks passed on the Xcode Debug build in the existing macOS account.

- Reset only ShotFinish’s grant and first-request flag. Cancelled the explanation, retried, and verified that a subsequent attempt with access off offered the correct System Settings pane.
- Enabled access, restarted through Xcode, opened the selection overlay and cancelled with Escape. Revoked access and restarted again. Capture was blocked and the recovery button reopened the correct pane. Restored access, restarted and captured successfully. Access was left enabled.
- Dragged in reverse to select 812 × 67 pixels. With 48 px padding on each side, Save as PNG produced the expected 908 × 163 image. Preview opened the Copy Image result from the clipboard. The content, framing and colors matched the saved PNG visually. Byte equality was not tested.

Still check shortcut persistence across an actual process restart, menu capture during a shortcut conflict, repeated triggers and both system appearances.

## Archive

Xcode archived the Release configuration. The app uses the development identifier `local.shotfinish`, ad hoc signing and Hardened Runtime. Strict signature verification passed. The executable contains arm64 and x86_64 slices. The deployment target is macOS 14.0. These build settings alone do not establish compatibility.

## Remaining hardware and distribution checks

Record the build, OS, Mac model, display scales, observed result and any failure for each run.

- [ ] On a clean macOS account, verify idle launch, first request, denial, Settings recovery, relaunch, revocation and recovery again. Confirm the app waits for an explicit capture.
- [ ] On physical Retina and external displays, compare crops of a known pixel grid, including reversed drags, negative origins and edge selections. Verify the menu mark in both system appearances.
- [ ] Use another app in a full-screen Space. Repeat the shortcut during selection, press Escape, and disconnect an external display during selection. Confirm no stuck panel, duplicate editor, pointer or overlay in output. Retry immediately.
- [ ] Exercise a large real capture while adjusting sliders. Check responsiveness and memory after repeated cancellation and editor close.
- [ ] Repeat on macOS 14, a current target macOS release and Intel hardware before making compatibility claims.
- [ ] Confirm the public name, owned bundle ID, developer team, supported configurations and release approval. Archive with Developer ID Application and Hardened Runtime. Use Organizer for direct distribution and notarization. Validate the stapled ticket and Gatekeeper assessment, then ZIP the approved app and record its checksum.
- [ ] On a second Mac, download that exact ZIP, verify the checksum, extract and launch normally through Finder. Do not bypass Gatekeeper. Grant capture access, relaunch if needed, select a region, annotate, copy into Preview and save a PNG. Compare both outputs, record the result and retain it with the release.
