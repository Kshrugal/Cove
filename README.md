# Cove

Open Cove.app on this Mac. The app starts in Home. macOS may request access when you visit protected folders.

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

Run from this directory on a Mac with Swift 6.4 and the macOS SDK.

```sh
./build.sh
swiftc -module-cache-path .build/modules Model.swift Tests.swift -o .build/tests
.build/tests
```
