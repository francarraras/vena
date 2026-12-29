# Vena

A keyboard launcher for Apple silicon Macs. Stack apps, files and folders as you search. Open the set once or name it and use it again. Built with [Blood](https://github.com/anomalyco/blood) and AppKit. No accounts, AI, telemetry, subscription or extension runtime.

<picture>
  <source media="(prefers-reduced-motion: reduce)" srcset="Preview.png">
  <img src="demo/Vena.webp" alt="Vena switches between Orbit, Accelerate and Eclipse with TextEdit and Downloads stacked, then finds TextEdit as you type txed." width="960">
</picture>

[Play the full film](https://francarraras.com/projects/vena/) (16.5 seconds, silent) · [Download MP4](https://github.com/francarraras/vena/raw/refs/heads/main/demo/Vena.mp4) · [Home screen](Home.png) · [Stack](Preview.png)

## Try it in a minute

**Early access · Apple silicon · macOS 15 or later**

[Download Vena 0.4.0](https://github.com/francarraras/vena/releases/download/v0.4.0/Vena-0.4.0-macos-arm64.zip) · [SHA-256](https://github.com/francarraras/vena/releases/download/v0.4.0/Vena-0.4.0-macos-arm64.zip.sha256) · [What's new](CHANGELOG.md)

If your **V** menu offers **Check for Updates…**, use it to update in place. Otherwise, unzip the download, quit any running copy of Vena, then drag **Vena.app** into **Applications** and open it. Look for the **V** in the menu bar, not the Dock.

The app is ad-hoc signed, not notarized by Apple. If macOS blocks the first open, [build from source](#build-from-source) or review [Apple’s guidance for opening downloaded apps](https://support.apple.com/en-us/102445). Only open a download you trust.

1. Type `txed` and press **Tab** to stack TextEdit. Type `Downloads` directly and press **Tab** again.
2. **⇧ Return** opens both once. Vena doesn't save this stack or log its members as recent launches. Plain **Return** still opens the highlighted result outside the workspace editor.
3. To keep a stack instead, press **⌘ S**, name it `Writing` and press **Return**. Find it with `@writing`. Use **⌘ K** → **Set Alias** to give it a shorter keyword.

In file search or a folder, **Tab** selects just the filename. Type the next name to stay in that scope, or **Esc** to leave it with your stack intact. Click a chip to remove it, or use **Backspace** in an empty search to undo your last pick. **+N** shows the full list before saving. Escape from regular search clears the stack. Closing the panel discards it. A saved workspace reopens paths in order, not window layouts.

Open Vena with **⌥ Space** or the V in the menu bar. The menu shows the active shortcut. If the saved shortcut is taken, Vena tries **⌥ Space**, **⌃ ⌥ Space**, then **⌃ ⌥ V** without replacing your preference. If all are taken, the menu still works. To quit, use **⌘ Q** or the menu.

### Choose a look

With Vena open, press **⌘ 1** for Orbit’s violet horizon, **⌘ 2** for Accelerate’s cut corners and light trails, or **⌘ 3** for Eclipse’s quieter, flat panel. Your search, selection and stack stay in place. You can also choose **Settings → Appearance**. Vena remembers the choice in macOS preferences, outside `library.json`. With `VENA_HOME` set, it lasts only for that session.

### Change the shortcut

Click the gear, press **⌘ ,** in Vena, or choose **Settings…** from the menu bar. Select **Command + Space** to use either Command key with the space bar. The active shortcut updates immediately. **Done** returns to your search and stack.

If **⌘ Space** is in use, your old shortcut stays active. Check **System Settings → Keyboard → Keyboard Shortcuts → Spotlight**. If “Show Spotlight search” uses **⌘ Space**, change or disable that shortcut, then select **Command + Space** again in Vena. Other launchers can also reserve it.

**Record Shortcut…** accepts Space with Command, Option or Control. For a letter or number, hold at least two of those modifiers. Shift is optional. Press **Esc** to cancel. Settings also lets you clear or pause recent launches.

### Check for updates

Choose **Check for Updates…** from the V menu, or open **Settings → Software Updates** to see your installed version and check there. Vena only checks when you ask. Save any unfinished stack before choosing **Install and Relaunch**. Your library and shortcut stay in place.

[Sparkle](https://sparkle-project.org/) checks a signed feed on GitHub and verifies an update before unpacking it. A check sends a normal HTTPS request, not your searches, library or a system profile. A new commit isn't a release. If a check fails, you can keep using Vena and try again later.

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

## Build from source

Install Xcode Command Line Tools and put [Blood 0.0.23](https://github.com/anomalyco/blood/releases/tag/v0.0.23) on `PATH`. Blood is pre-alpha; newer compilers may not be compatible. If you use a wrapper instead of the packaged compiler, set `BLOOD_ROOT` to the toolchain directory containing its license notices.

```sh
git clone https://github.com/francarraras/vena.git
cd vena
make check
make run
```

The first `make` downloads the pinned Sparkle SDK and checks its SHA-256 digest. Run `make sparkle` to prepare the framework and headers before using `blood` commands directly. Development builds do not require a signing key.

## Contribute

[Report a bug](https://github.com/francarraras/vena/issues/new?template=bug.yml) · [Suggest a feature](https://github.com/francarraras/vena/issues/new?template=feature.yml)

Keep each pull request focused on one change. Describe the result, link the issue if there is one, and include a failing example where practical. Remove personal paths and names from reports and screenshots.

[GitHub Actions](https://github.com/francarraras/vena/actions/workflows/verify.yml) builds and tests the app on Apple silicon, compiles the UI driver and checks the extracted ZIP. Run the interactive checks below on a Mac for changes to the launcher.

- `make check`: native Blood tests, check/lint, bundle verification and isolated CLI tests.
- `make ui-check`: in a logged-in desktop session with Spotlight available. Briefly shows a real test panel with a disposable profile, exercises two temporary background apps through Launch Services, and reports first presentation, recall and edit latency. These are app timings through AppKit drawing, not screen refresh times.
- `make bench`: ranks 2,048 synthetic candidates in memory and times fresh CLI processes with warm filesystem caches. `tests/bench.py` also accepts two executable paths for alternating comparisons.
- `make dist`: checks the app and creates an arm64 development ZIP and SHA-256 file under `target/`. No upload.
- `/usr/bin/python3 tests/update_fixture.py` after `make check`: open the printed test app and use its update button. The local server offers a signed upgrade, a current version, a modified feed, a mismatched app identifier and a corrupt archive. Only the disposable copy should update. Quit it before stopping the server.

`src/` contains Blood ranking, calculator, workspace storage and UI state. `native/` bridges the panel, hotkey, Spotlight, filesystem and Launch Services. `tests/` exercises the CLI and native launcher. `demo/` contains the film and its editable Bloodshot scene.

### Preparing an update

On the signing Mac, keep Sparkle’s `org.blood-lab.vena` signing key in the login Keychain and back it up securely. Only its public key belongs in the app. Losing the private key means existing installs can’t accept new updates.

1. Increase `CFBundleVersion` in `Info.plist` for each release. Use a new `CFBundleShortVersionString` and match `package.blood` to it. Update the download links and [changelog](CHANGELOG.md).
2. Run `make update-package` and `make ui-check`. The first command prepares the ZIP, checksum and signed `target/appcast.xml` locally. Nothing is uploaded. Sparkle signatures don’t replace Apple Developer ID signing or notarization.
3. For an approved release, attach the exact ZIP and checksum to the GitHub release tagged `v<version>`. Verify the download before copying `target/appcast.xml` to `appcast.xml` on `main`. Don’t edit the signed XML or repackage the ZIP. Check from a previous build after the feed is live.

## Rebuild the demo (optional)

To regenerate the six-second README loop from [the full film](demo/Vena.mp4), run `sh demo/preview.sh` from the Vena repo with FFmpeg and its `libwebp_anim` encoder. The loop is sped up for the README; it isn't a benchmark.

The film shows the same selection and stack in all three themes, then follows `t` → `tx` → `txe` → `txed`. The **2.3 ms** figure comes from the first Apple M4 Max run without image capture: 40 field edits through AppKit’s `displayIfNeeded` (median 2.29 ms, p95 6.35 ms). Two repeat runs had medians of 2.86 and 3.01 ms. These are app timings, not display refresh or app launch. The film sets the typing rhythm separately.

The [Bloodshot scene](demo/bloodshot/src/examples/flagship/vena.blood), [native captures and sky shader](demo/bloodshot/assets/vena/) stay out of the app. To render on Apple silicon with Metal and FFmpeg, start in the Vena repo:

```sh
git clone https://github.com/anomalyco/bloodshot.git ../bloodshot-vena
git -C ../bloodshot-vena checkout --detach 6ec06a28b1957b1719ffedb4e9dbbbc68ff23489
cp -R demo/bloodshot/. ../bloodshot-vena/
cd ../bloodshot-vena
./scripts/bloodshot setup
./scripts/bloodshot verify vena
./scripts/bloodshot render vena target/Vena.mp4 --backend ffmpeg
```

To refresh the artwork before copying the scene, run `make target/VenaQA` and `VENA_CAPTURES="$PWD/target/plates" sh tests/ui-check.sh run` from the Vena repo on a 2× display. Review the images for personal paths and app names. Replace just the film’s captures with `cp target/plates/{home,mark,stack,stack-accelerate,stack-eclipse,type-t,type-tx,type-txe,type-txed}.png demo/bloodshot/assets/vena/`. Run `sh tests/ui-check.sh run` without `VENA_CAPTURES` for timing.

[MIT license](LICENSE). Vena is independent of Anomaly and Raycast.
