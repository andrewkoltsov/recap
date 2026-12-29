# Recap

Recap is a macOS menu bar app that records a call and transcribes it on your Mac. Your microphone and the sound of other apps are saved as separate tracks. It handles speech that mixes Russian and English.

![Recap icon in the menu bar: idle, busy, ready, error and recording states](docs/indicator.png)

[Руководство на русском](docs/GUIDE.ru.md) · [Changelog](CHANGELOG.md)

## Features

- **Local transcription.** Parakeet models run on the Mac. The network is used only to download a model, after you confirm.
- **Two tracks.** The transcript separates you from everyone else, with timestamps.
- **Echo suppression (optional, off by default).** Without headphones the microphone picks up your speakers. Tick **Echo suppression** in the menu, and repeats move to `echo.md`. Matching is fuzzy, because the two tracks are recognized separately. The filter can therefore remove a similar phrase with a different meaning, so check `echo.md` when the wording matters. The audio is never changed. The setting applies to new transcriptions and retries.
- **Speaker numbers (experimental).** An optional model tells up to four other voices apart. It can merge similar voices.
- **Recovery.** Audio goes straight to disk. After a crash, Recap transcribes what was saved.
- **Analysis where you want it.** Codex, Claude Code, ChatGPT or your own command, such as a local model.
- **English and Russian interface.**

## Requirements

- Apple Silicon and macOS 15 or later
- About 710 MB for a model and 230 MB per hour of recording
- To build: Apple Command Line Tools, Rust 1.86 or later and CMake

## Install

There is no notarized download yet, so build the app yourself:

```bash
./signing.sh setup
./build.sh
```

`signing.sh setup` runs once per Mac. It creates a local certificate in your login keychain, so macOS keeps the app's permissions between builds. To skip it for a one-off build, run `RECAP_ADHOC=1 ./build.sh`.

To put the build into Applications, quit Recap and run `./install.sh`. Building alone never changes the installed app. `install.sh` accepts only builds signed by your local certificate, and replaces only an installed Recap signed by the same one. If it is interrupted, the previous app is put back, or kept in a folder whose path is printed.

`./dev.sh` builds and installs in one step. If Recap is running, it waits until you quit Recap and its worker has ended, then installs. It never quits Recap for you. Press Ctrl+C to stop waiting: the build stays in `build/`. If another build replaces the file during the wait, nothing is installed.

`build.sh` and `dev.sh` take no arguments. The output is always `build/`, which must not be a symbolic link. Apps there that are not Recap builds are never deleted.

## Use

1. In **Models**, download Parakeet Ultra. You can record before it is ready.
2. Get everyone's consent to be recorded.
3. Choose **Start Recording** or press **⇧⌥⌘R**. Allow microphone and Screen & System Audio Recording access. Recap does not save any video.
4. Press the shortcut again to stop. The transcript appears in the menu and in **History**.
5. Under **Analysis**, choose where the transcript goes.

Muting yourself in Zoom does not mute Recap. It records sound from all apps, including notifications. Headphones still give the best result: when you talk over someone on speakers, some of your words can be lost.

## Privacy

Recordings stay in `~/Library/Application Support/Recap/Calls/` until you delete them. They are not encrypted by Recap.

| Analysis target | What it receives | When |
|---|---|---|
| Codex, Claude Code | A prompt and the file path | You send the draft |
| ChatGPT | The whole transcript, through the clipboard | You paste and send it |
| Your command | The whole transcript, on standard input | As soon as you choose to analyze |

Your command also gets the file path in `RECAP_TRANSCRIPT`. Its output is saved as `analysis.md` beside the recording. Recap requests separate macOS permission handling for the command. This requires an undocumented system function. If unavailable, Recap refuses to start the command. The command still runs as your user and can read files or access the network. Only use commands you trust.

## Tests

```bash
build/Recap-smoke.app/Contents/MacOS/Recap
swiftc Language.swift Audio.swift StopTests.swift -o build/stop-tests && build/stop-tests
swiftc -O Language.swift Models.swift ModelTests.swift -o build/model-tests && build/model-tests "$(mktemp -d)/check"
./test.sh build/Recap.app/Contents/MacOS/recap-core
```

`build.sh` runs the Rust tests. `test.sh` needs an installed model and the system voices Milena, Samantha and Zosia. The tests use synthetic speech and simulated events. They do not capture live audio.

## How it is built

A Swift app records with ScreenCaptureKit and shows the menu. A separate Rust process, `recap-core`, transcribes with [transcribe.cpp](https://github.com/handy-computer/transcribe.cpp). The version is set in `Cargo.toml`.

## License

Recap's code is under the [MIT License](LICENSE). Models and libraries have their own terms, and the optional speaker model uses the NVIDIA Open Model License: see [Notices.txt](Notices.txt) and the [license audit](Recap-LICENSE-AUDIT.md) (in Russian).
