# Vena

A keyboard launcher for Apple silicon Macs. Find apps, files and settings, convert units, or open the tools for a whole project with one keyword. Built with [Blood](https://github.com/anomalyco/blood) and AppKit. No accounts, AI, telemetry, subscription or extension runtime.

![Vena showing a keyboard search for TextEdit](Preview.png)

## Try it in a minute

**Early access, 0.2.0.** Targets macOS 15 or newer on arm64. Use Xcode Command Line Tools and [Blood 0.0.23](https://github.com/anomalyco/blood/releases/tag/v0.0.23) on `PATH`. Blood is pre-alpha; newer compilers may not be compatible. Build locally from source: the development app is ad-hoc signed, not notarized, and macOS may block a downloaded copy. No service or API key is required.

```sh
make check
make run
```

1. Type `txed` and press **Tab** to stage TextEdit. Replace the query with `Downloads` and press **Tab** again.
2. Press **⌘ S**, name it `Writing`, then press **Return**. Find it again with `@writing`.
3. Press **⌘ K**, choose **Set Alias**, type `desk` and save. Next time type `desk` and press **Return** to open both. A workspace opens an ordered list of paths; it does not restore windows or documents from earlier sessions.

Summon Vena with **⌥ Space** or the V in the menu bar. If the shortcut is taken, check the menu for **⌃ ⌥ Space** or **⌃ ⌥ V**. If all are taken, the menu still works. Search `> change global shortcut` to switch. To quit, use **⌘ Q** while the panel is open, or the menu.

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

The optional `Vena-Bloodshot-source.zip` contains the demo scene and five captures, not an app dependency. Extract it into a Bloodshot source checkout at `6ec06a28b1957b1719ffedb4e9dbbbc68ff23489`. With the engine set up, run `./scripts/bloodshot verify vena` and `./scripts/bloodshot render vena target/Vena.mp4 --backend ffmpeg`.

[MIT license](LICENSE). Vena is independent of Anomaly and Raycast.
