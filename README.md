# Vena

A keyboard launcher for Apple silicon Macs. Stack apps, files and folders as you search. Open the set once or name it and use it again. Built with [Blood](https://github.com/anomalyco/blood) and AppKit. No accounts, AI, telemetry, subscription or extension runtime.

![Vena showing a Stack while you keep searching](Preview.png)

[Home screen](Home.png) · [Watch the workspace demo](demo/Vena.mp4) (15.5 seconds, silent, filmed in Vena 0.2)

## Try it in a minute

**Early access, 0.3.0.** Targets macOS 15 or newer on arm64. Use Xcode Command Line Tools and [Blood 0.0.23](https://github.com/anomalyco/blood/releases/tag/v0.0.23) on `PATH`. Blood is pre-alpha; newer compilers may not be compatible. Build locally from source: the development app is ad-hoc signed, not notarized, and macOS may block a downloaded copy. No service or API key is required.

```sh
git clone https://github.com/francarraras/vena.git
cd vena
make check
make run
```

1. Type `txed` and press **Tab** to stack TextEdit. Type `Downloads` directly and press **Tab** again.
2. **⇧ Return** opens both once. Vena doesn't save this stack or log its members as recent launches. Plain **Return** still opens the highlighted result outside the workspace editor.
3. To keep a stack instead, press **⌘ S**, name it `Writing` and press **Return**. Find it with `@writing`. Use **⌘ K** → **Set Alias** to give it a shorter keyword.

In file search or a folder, **Tab** selects just the filename. Type the next name to stay in that scope, or **Esc** to leave it with your stack intact. Click a chip to remove it, or use **Backspace** in an empty search to undo your last pick. **+N** shows the full list before saving. Escape from regular search clears the stack. Closing the panel discards it. A saved workspace reopens paths in order, not window layouts.

Open Vena with **⌥ Space** or the V in the menu bar. The menu shows the active shortcut. If the saved shortcut is taken, Vena tries **⌥ Space**, **⌃ ⌥ Space**, then **⌃ ⌥ V** without replacing your preference. If all are taken, the menu still works. To quit, use **⌘ Q** or the menu.

### Change the shortcut

Click the gear, press **⌘ ,** in Vena, or choose **Settings…** from the menu bar. Select **Command + Space** to use either Command key with the space bar. The active shortcut updates immediately. **Done** returns to your search and stack.

If **⌘ Space** is in use, your old shortcut stays active. Check **System Settings → Keyboard → Keyboard Shortcuts → Spotlight**. If “Show Spotlight search” uses **⌘ Space**, change or disable that shortcut, then select **Command + Space** again in Vena. Other launchers can also reserve it.

**Record Shortcut…** accepts Space with Command, Option or Control. For a letter or number, hold at least two of those modifiers. Shift is optional. Press **Esc** to cancel. Settings also lets you clear or pause recent launches.

### More ways to use Vena

| Try | Result |
|---|---|
| `?` | Search the keyboard guide |
| `app sysset` · `> sound` · `@` | Limit results to apps, commands/settings, or workspaces |
| **⌘ F** · `~/Downloads/` · **⌘ →** on a folder | Search by filename via Spotlight, browse by path, or enter a folder |
| **⌘ K** · **⌘ P** · **⌘ ↩** · **⇧ ⌘ C** | Actions, pin, reveal in Finder, copy path |
| `200 * 7.5%` · `12 km to mi` · `72 f to c` | Calculate or convert; Return copies the answer |
| `> pause recent` · `> resume recent` | Clear and stop remembering launches, or turn history back on |

## What stays on this Mac

`~/Library/Application Support/Vena/library.json` holds pins, aliases, workspace names and absolute paths, shortcut preference, and up to 12 recent app/workspace launches. Vena doesn't save typed queries or track the clipboard. Pause history before opening sensitive projects. File search asks macOS Spotlight for names in your home folder, excludes hidden paths and `~/Library/`, and depends on macOS indexing and access permissions. Explicit path browsing reads one folder at a time. Opening a file invokes its system handler; other apps, cloud folders and network mounts may use the network.

Workspaces check that every member exists before opening any. A later macOS launch failure can still leave some apps open. Removing a workspace never removes its files. To start separately, set `VENA_HOME` to a directory and run the executable directly. Back up `library.json` before trying an older version. If a save conflicts, reopen the panel to reload rather than overwriting another process's edits.

## Script it

```sh
v=target/Vena.app/Contents/MacOS/Vena
"$v" search '1 GiB to MiB'
"$v" workspace Writing /System/Applications/TextEdit.app "$HOME/Downloads"
"$v" members Writing
"$v" alias /System/Applications/TextEdit.app write
"$v" search write
```

Search and members return JSON. `workspace` replaces an existing set with the same name. An empty alias removes it. Use absolute paths. The CLI never launches search results.

## Contribute

- `make check`: native Blood tests, check/lint, bundle verification and isolated CLI tests.
- `make ui-check`: in a logged-in desktop session with Spotlight available. Briefly shows a real test panel with a disposable profile, exercises two temporary background apps through Launch Services, and reports first presentation, recall and edit latency. These are app timings through AppKit drawing, not screen refresh times.
- `make bench`: ranks 2,048 synthetic candidates in memory and times fresh CLI processes with warm filesystem caches. `tests/bench.py` also accepts two executable paths for alternating comparisons.
- `make dist`: checks the app and creates an arm64 development ZIP and SHA-256 file under `target/`. No upload.

`src/` contains Blood ranking, calculator, workspace storage and UI state; `native/` bridges the panel, hotkey, Spotlight, filesystem and Launch Services. For a bug report include macOS, `blood --version`, the smallest reproducing query and expected result. Replace personal paths and names first. Changes should include a failing case where practical.

## Rebuild the demo (optional)

The [Bloodshot scene](demo/bloodshot/src/examples/flagship/vena.blood) and [five native captures](demo/bloodshot/assets/vena/) are separate from the app. To render the original Vena 0.2 film, start in the Vena repo with FFmpeg installed:

```sh
git clone https://github.com/anomalyco/bloodshot.git ../bloodshot-vena
git -C ../bloodshot-vena checkout --detach 6ec06a28b1957b1719ffedb4e9dbbbc68ff23489
cp -R demo/bloodshot/. ../bloodshot-vena/
cd ../bloodshot-vena
./scripts/bloodshot setup
./scripts/bloodshot verify vena
./scripts/bloodshot render vena target/Vena.mp4 --backend ffmpeg
```

[MIT license](LICENSE). Vena is independent of Anomaly and Raycast.
