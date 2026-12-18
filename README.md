# Commit Compliments

A small macOS menu bar app that shows you a compliment in Notification Center every time you make a git commit.

> "Look at you, shipping like a pro."

It works in every repo on your machine through a global git hook, and it still runs any `post-commit` hook a repo already has.

## Install

You need macOS and the Swift toolchain (Xcode or the Command Line Tools).

```sh
git clone https://github.com/ThatGuyHS/CommitCompliments.git
cd CommitCompliments
./build.sh && ./install.sh
open /Applications/CommitCompliments.app
```

`install.sh` copies the app to `/Applications` (or `~/Applications` if that isn't writable) and points `git config --global core.hooksPath` at the app's hook folder. If you already have a global hooks path, the script prints a warning and replaces it, so edit `install.sh` first if you want to keep yours.

Try it:

```sh
cd /tmp && mkdir cc-test && cd cc-test && git init -q && touch f && git add f && git commit -m "first"
```

## The menu bar app

Click the ✨ icon to see the last compliment and which repo and commit earned it. From there you can turn notifications on or off, have macOS read compliments aloud with `say`, install or remove the git hook, fire a test compliment, and open the compliment list or the history file.

## How it works

There are two binaries. `git-compliment` is a small CLI that the hook calls in the background after each commit. It reads `config.json`, picks a random line from `compliments.json`, shows it with `osascript` (and `say` if speech is on), and appends it to `history.json`, which keeps the last 200 entries. The SwiftUI menu bar app reads the same files every two seconds and writes your settings back to `config.json`.

Everything lives in one folder:

```
~/Library/Application Support/CommitCompliments/
  bin/git-compliment
  hooks/post-commit
  compliments.json   # edit to add your own
  config.json
  history.json
```

The source is in `Sources/CLI/main.swift` (the hook helper) and `Sources/App/main.swift` (the menu bar app). The default 40 compliments are in `Resources/compliments.json`.

## Notes

The first notification triggers a macOS permission prompt for Script Editor, because notifications go through `osascript`. If you decline, compliments are still logged to the history but no banner appears. You can allow it later under System Settings → Notifications → Script Editor.

The app is only ad-hoc signed. If Gatekeeper blocks it, run:

```sh
xattr -dr com.apple.quarantine /Applications/CommitCompliments.app
```

## Uninstall

```sh
./uninstall.sh
```

This removes the app and the global hook setting. Your compliments, config and history stay in `~/Library/Application Support/CommitCompliments/` until you delete that folder.

## License

MIT
