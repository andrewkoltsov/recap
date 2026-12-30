# Recap

![Illustration of the Recap menu with a made-up conversation](docs/recap.png)

Recap is a macOS menu bar app that records a call and transcribes it on your Mac. Your microphone and the sound of other apps are saved as separate tracks. It handles speech that mixes Russian and English.

[User Guide](docs/GUIDE.md) · [Руководство на русском](docs/GUIDE.ru.md) · [Privacy](PRIVACY.md) · [Changelog](CHANGELOG.md)

## Features

- **Local transcription.** Parakeet models run on your Mac. Once a model is installed, recording and transcription work offline.
- **Two tracks.** The transcript separates you from everyone else, with timestamps.
- **Recovery.** Audio goes straight to disk. After a crash, Recap transcribes what was saved.
- **Analysis where you want it.** Codex, Claude Code, ChatGPT or your own command, such as a local model.
- **Echo suppression (optional).** Removes repeats that the microphone picked up from your speakers.
- **Speaker numbers (experimental, optional).** Tells up to four other voices apart. It can confuse similar voices.
- **English and Russian interface.**

## Requirements

- Apple Silicon and macOS 15 or later
- About 710 MB for a model and 230 MB per hour of recording
- To build: Apple Command Line Tools (`xcode-select --install`), [Rust](https://rustup.rs) 1.86 or later and [CMake](https://cmake.org/download/)

## Quick start

There is no ready-made download yet, so you build the app yourself. In a terminal, run:

```bash
git clone https://github.com/andrewkoltsov/recap.git
cd recap
./signing.sh setup   # once per Mac
./build.sh
./install.sh
```

1. Open Recap from Applications. It appears in the menu bar as a waveform.
2. In **Models**, download Parakeet Ultra. You can start recording before it is ready.
3. Get everyone's consent to be recorded.
4. Choose **Start Recording** or press **⇧⌥⌘R**. Allow access to the microphone and to Screen & System Audio Recording. Recap does not save any video.
5. Press the shortcut again to stop. The transcript appears in the menu and in **History**.
6. Under **Analysis**, choose where transcripts go, then start the analysis from the menu when you want it.

The first build downloads Rust packages. `signing.sh setup` creates a local certificate in your login keychain, so macOS keeps the app's permissions between builds.

If your account cannot write to `/Applications`, install into your own Applications folder instead. Do not use `sudo`:

```bash
mkdir -p ~/Applications
RECAP_APPS=~/Applications ./install.sh
```

Then open Recap from the Applications folder in your home folder.

## Good to know

![Recap icon in the menu bar: idle, busy, ready, error and recording states](docs/indicator.png)

- Muting yourself in Zoom does not mute Recap. It records sound from all apps, including notifications.
- Sleep ends a recording. Recap keeps an idle Mac awake while it records, but closing the lid or choosing Sleep stops the recording. What was recorded is saved and transcribed. Recording does not resume after waking, so start it again.
- Headphones give the best result. When you talk over someone on speakers, some of your words can be lost.
- **Echo suppression** is off by default. Matching is fuzzy, so it can remove a similar phrase with a different meaning. Removed phrases are saved in `echo.md`: check it when the wording matters. The audio is never changed. The setting applies to new transcriptions and retries.

## Privacy

Recap has no account or telemetry. Its only network requests are model downloads, after you confirm. Recordings stay in `~/Library/Application Support/Recap/Calls/` until you delete them. Recap does not encrypt them.

Nothing is handed over until you start an analysis. Then this happens at once:

| Analysis | What Recap hands over immediately | What you do next |
|---|---|---|
| Codex, Claude Code | A prompt and the file path, in a link that opens the app with a draft | Review and send the draft |
| ChatGPT | A prompt and the whole transcript, on the clipboard. Other apps can read it, and clipboard syncing can send it to other devices, before you paste | Paste and send it |
| Your command | A prompt and the whole transcript, on standard input | Nothing, it is already running |

Recap does not control what another app does with a link, a file path or the clipboard, even before you press Send.

Your command runs as your user and can read files or use the network, so only use commands you trust. Its output is saved as `analysis.md` beside the recording. [PRIVACY.md](PRIVACY.md) covers files, the clipboard, links, commands and logs in detail.

## Update and build

To update, get the latest source first. In your existing clone, on the `main` branch, run:

```bash
git pull --ff-only
```

Then quit Recap and run `./build.sh` and `./install.sh` again. Or run `./dev.sh`, which builds, waits until you quit Recap and its worker has ended, and installs. It never quits Recap for you. Press Ctrl+C to stop waiting: the build stays in `build/`. If another build replaces the file during the wait, nothing is installed.

- If you installed into `~/Applications`, set the folder at every update: `RECAP_APPS=~/Applications ./install.sh` or `RECAP_APPS=~/Applications ./dev.sh`.
- Building alone never changes the installed app.
- `install.sh` accepts only builds signed by your local certificate, and replaces only a Recap signed by the same one. If it is interrupted, the previous app is put back, or kept in a folder whose path is printed.
- `build.sh` and `dev.sh` take no arguments. The output is always `build/`, which must not be a symbolic link. Apps there that are not Recap builds are never deleted.
- `RECAP_ADHOC=1 ./build.sh` makes a one-off build without the certificate. `install.sh` refuses it, and macOS treats each such build as a new app.

## Tests

```bash
bash ci.sh
```

This checks formatting and lint, makes a throwaway build, and runs the Rust and Swift tests, the menu test and the license inventory. It needs Python 3.11 or later, but no model. The tests use simulated events and do not capture live audio.

To test transcription with synthetic speech, install a model and the system voices Milena, Samantha and Zosia, then run:

```bash
./test.sh build/Recap.app/Contents/MacOS/recap-core
```

## How it is built

A Swift app records with ScreenCaptureKit and shows the menu. A separate Rust process, `recap-core`, transcribes with [transcribe.cpp](https://github.com/handy-computer/transcribe.cpp). The version is set in `Cargo.toml`, and the build number is derived from it.

See [CONTRIBUTING.md](CONTRIBUTING.md) to take part and [SECURITY.md](SECURITY.md) to report a vulnerability.

## License

Recap's code is under the [MIT License](LICENSE). Models and libraries have their own terms, and the optional speaker model uses the NVIDIA Open Model License: see [Notices.txt](Notices.txt) and the [license audit](Recap-LICENSE-AUDIT.md).
