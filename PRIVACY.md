# Privacy in Vena

Vena has no account, analytics or telemetry. It doesn’t save your searches, monitor the clipboard or upload your library.

## What Vena remembers

A temporary **Stack** lasts until you close the panel. Opening it once doesn’t add its members to Vena’s recent launches. Saving it as a **workspace** keeps the name and full paths, not copies of your files. Removing a workspace leaves the files alone.

Vena stores your workspaces, pins, aliases, launcher shortcut, history setting and recent launches in one plain-text file:

`~/Library/Application Support/Vena/library.json`

Keep it private. Paths can reveal your Mac username, folder names and projects.

### Control recent launches

By default, up to **12 distinct apps and workspaces** you open through Vena can move higher in results. Vena doesn’t add individual files, folders or calculations to that list.

- In **Settings**, choose **Clear History…** to empty the list once.
- Turn off **Remember recent launches** to clear the list and stop saving new entries. Turn it back on to start fresh. You can also use `> pause recent` and `> resume recent`.

Neither action removes pins, aliases or workspaces. Other apps and macOS may keep their own recent items.

### Appearance and tips

Vena keeps appearance in local macOS preferences, outside the library. Builds with **Stack Tips** keep one local preference to stop showing automatic tips after you hide them or reach the two-item tip. An interrupted first search does not set that preference. No step history, searches or analytics are recorded.

If you launch Vena with `VENA_HOME` set to a separate folder, it uses `library.json` there instead. Appearance and tips last only for that session, without reading or changing your usual choices.

## Search, clipboard and other apps

- **Search.** Vena looks for installed apps locally. File search asks macOS Spotlight to match names in your home folder, not file contents. Vena filters out `~/Library/` and paths with dot-prefixed names. Results depend on indexing and permissions. Typing a path browses one folder at a time.
- **Clipboard.** Copying a path or a calculation result puts it on the system clipboard. Other apps or devices using Universal Clipboard may have access to it. Vena keeps no clipboard history.
- **Opening items.** Vena asks macOS to open items with their usual apps or reveal them in Finder. Those apps, cloud folders and network drives may use the network, even when checking whether a path exists.

## Updates and web links

**Check for Updates…** asks Sparkle to fetch a signed update list from GitHub. Checks are manual. Sparkle verifies an update you choose to download. GitHub receives ordinary web request details such as your IP address, not your searches, library or a system profile.

In builds with **V → Help & Feedback**, choosing a link opens a public page in your browser. Opening the menu alone makes no request. Vena doesn’t attach diagnostics or submit a report for you.

## Reporting a problem

[GitHub bug reports](https://github.com/francarraras/vena/issues/new?template=bug.yml) and [feature requests](https://github.com/francarraras/vena/issues/new?template=feature.yml) are public. Use sample searches and paths. Check screenshots and error messages for private details. Never attach `library.json`.

For a security or privacy concern, **don’t post details publicly**. Use the contact on the [Vena project page](https://francarraras.com/projects/vena/) to ask for a private channel first. Leave sensitive details out of that first message.
