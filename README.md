<img src="icon/icon.png" width="128" alt="ScreenClip icon">

# ScreenClip

A tiny Mac menu bar app that records part of your screen and copies the video to your clipboard.

**[Download ScreenClip](https://github.com/davecoffin/ScreenClip/releases/latest/download/ScreenClip.zip)** (Apple Silicon, macOS 15 or later, notarized by Apple)

## Install

1. Unzip the download, drag ScreenClip to Applications and open it.
2. Allow Screen Recording when asked, then reopen the app.

## Use

1. Press **⌘⇧2** and drag a box. Recording starts when you let go. Press Esc to cancel.
2. Press **⌘⇧2** again, or click the menu bar icon, to stop.
3. Paste. The clipboard holds an `.mp4` file, so it works in apps that accept pasted files.

It records video only, with no audio. Clips are stored on your Mac in `~/Library/Caches/ScreenClip`. Clips older than 7 days are deleted the next time you record. The app makes no network requests.

## Build from source

You need Xcode or its command line tools. `build.sh` compiles, signs and installs the app to `/Applications`. It signs with a Developer ID certificate. If you don't have one, change `--sign "Developer ID Application"` to `--sign -`; macOS may then ask for Screen Recording permission again after each rebuild.

```bash
./build.sh
```

To change the shortcut, edit the top of `main.swift`.

## License

[MIT](LICENSE)
