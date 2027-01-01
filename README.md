# Cove

Cove is a native SwiftUI and AppKit file manager for macOS. Browse two locations at once, collect files across tabs and review photos or videos in the same window.

[Download Cove 1.3 for Mac](https://github.com/Kshrugal/Cove/releases/download/v1.3/Cove-1.3-universal.dmg) · [Release notes and SHA-256 checksum](https://github.com/Kshrugal/Cove/releases/tag/v1.3)

## Install

Cove targets macOS 14 or later on Apple silicon and Intel. Open the disk image, drag Cove into Applications, eject the image and launch Cove from Applications. Cove starts in Home. macOS may request access when you visit protected folders.

The app is ad hoc signed and has no Developer ID signature or Apple notarization. macOS may block the downloaded app. See [Apple’s app safety guidance](https://support.apple.com/en-us/102445) or build from source using the instructions below.

To check the download, put the DMG and its `.sha256` file in the same directory and run this command from that directory.

```sh
shasum -a 256 -c Cove-1.3-universal.dmg.sha256
```

## What’s new in 1.3

| Task | How |
| --- | --- |
| Find an action | Press ⌘K and type part of an action, pinned path or workspace name. Return runs the highlighted item. Escape dismisses the panel. |
| Group a folder | Open the sort menu and choose Date Modified, Kind, Size or None. List and grid use the same display order. |
| Save a workspace | Press ⌥⌘S to name the current arrangement. Use the sidebar to restore it. The workspace menu lets you switch back or forget a saved layout. |
| Tag files | Right-click a selection and choose Finder Tags. Match a complete tag name with `tag:review` or pick a tag in the type filter. |
| Create a ZIP | Select items in the same folder and choose Tools → Compress. Existing archive names are protected. |
| Invert selection | Press ⇧⌘I. The selection toolbar also offers Quick Look, shelf, copy and more actions. |
| Copy to a favorite | Drop local files on a sidebar folder to queue a copy. |

Workspaces store folder paths, view modes, filters, search text, thumbnail sizes, sort order and split-pane settings in local preferences. A restored recursive search runs again. Forgetting a workspace leaves files untouched. The temporary Switch Back entry lasts for the window session.

Grid counts include immediate children of local folders and respect the hidden-file setting. Counting stops after 1,000 items. Counts for direct children of Home are off by default to avoid unexpected permission prompts. Use the half-filled circle in the toolbar to enable them. Size groups use decimal file sizes and keep folders separate. Date groups use local calendar days. Tag names use macOS metadata and require a writable volume that supports tags. ZIP creation uses the system zip tool, stores symbolic links as links and does not preserve all Finder metadata. Keep originals if metadata matters.

## Glass and windows

Choose the half-filled circle in the toolbar. Move the slider toward Clear to see more of the desktop and windows behind Cove. Move toward Frosted to increase contrast. The system Reduce Transparency preference takes precedence. No screen recording permission is needed.

⌘N opens another window at the current folder. Each window has its own tabs, split view, file shelf, transfer queue and undo history. Right-click a folder to open it in a new window. ⌘⇧[ and ⌘⇧] switch tabs.

## Media

- ⌘1 shows a list. ⌘2 opens the thumbnail grid with a size slider. Hover across a video thumbnail to sample different frames. Enable thumbnails and turn off Reduce Motion for skimming.
- ⌘3 opens Gallery. Use the filmstrip, arrows or four-second slideshow. Rotation and zoom only change the preview. Photos are sampled up to 3072 pixels on the longer edge. Click Play to start supported video or audio.
- ⌘I toggles the inspector. Select one item for a preview, path and metadata, or several to see combined file size excluding folder contents.
- Preview support varies by codec and installed Quick Look providers. Open the original in its default app with ⌘O. The toolbar appearance menu can disable thumbnail requests in lists and grids.

## Search and collection

Use the All menu for type filters. Try `ext:jpg,heic days:7` for pictures modified in the last week or `ext:mov,mp4 min:100` for movies at least 100 MB. Add words to match filenames in any order. Size filters use whole decimal MB. Right-click a result to show its containing folder.

⇧⌘B adds the selection to the file shelf. Gather files from several tabs in one window, navigate to the destination and use the tray button to copy them together. The shelf holds paths until the window closes. Moving a source can invalidate its path. Clear Shelf only removes the references.

## Everyday use

- ⌘T opens a tab. ⇧⌘S opens a second pane that stays put when you switch tabs.
- Select files and click Copy or Move in the source pane. Arrows point to the destination. Dropping file URLs onto a pane requests a copy into its current folder.
- ⌘F filters the current list in memory. ⇧⌘F searches nested filenames, up to 3,000 matches. Access restrictions may limit results. ⌘R refreshes.
- Space previews a selection. Return renames it. ⌘O opens it. ⌘Delete requests confirmation before moving items to Trash.
- ⌘L edits the path inline. ⇧⌘G opens a path dialog. ⌘↑ goes up. ⇧⌘. toggles hidden files. Click the pin beside the path to save a folder.
- Right-click for clipboard actions, including Copy Path and Move Here.

## Tools and shortcuts

- ⌥⌘N creates a blank file. ⇧⌘N creates a folder. ⌘D duplicates the selection with an available name. Select multiple rows and choose Number Items to preview a numbered rename in view order.
- Right-click Cut and paste in Cove to move. ⌥⌘V explicitly moves copied file URLs. Dragging onto a pane copies into the current folder. Additional transfers queue behind the active one.
- ⇧⌘T reopens a closed tab during this session. ⌃⌘S hides the sidebar. ⌥⌘T opens the active directory in Terminal.
- The opposing arrows in split view select visible names that exist on only one side. Comparison is case-sensitive, immediate children only, and ignores contents and modification times.
- ⌥⌘Z undoes one move, rename or recoverable Trash action per press. Cove keeps up to 100 individual steps in memory and checks the file identity before restoring. Copies and new files are excluded.
- The Cove menu toggles trackpad feedback. The interface follows Reduce Motion. Liquid Glass uses macOS 26 or newer, with a material fallback for older systems.

## Opening folders from other apps

Keep the app in a stable location. From the Cove menu choose Use Cove for Folders and approve any macOS prompt. To switch back choose Restore Finder for Folders before removing Cove. This requests a public.folder association. The desktop, Finder-specific commands, device management and system file dialogs remain under macOS control.

## Limits

There is no automatic batch rollback. A name conflict or other error stops the batch, leaving earlier completed items in place. Verify the destination before moving important data. The app is locally ad hoc signed.

## Build and test

Run from this directory with Swift and the macOS 26 or newer SDK. The app targets macOS 14 or newer. Development checks used Swift 6.4 on Apple silicon. The verification script uses temporary files for move, copy, tagging and archive tests, then builds and verifies the locally signed app.

```sh
./verify.sh
open Cove.app
```

Use `./test.sh` for a faster model check on a volume without Finder tags. Generated bundles and build caches are ignored by Git.


### Packaging

Run `./package.sh` on macOS to build a universal disk image in `.build/`. It compiles in a clean staging directory, verifies the image, mounts it read-only, checks both executable architectures, compares the app contents and writes a SHA-256 sidecar. This script uses local ad hoc signing only.
