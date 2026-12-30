# Recap guide

[README](../README.md) · [Privacy](../PRIVACY.md) · [Changelog](../CHANGELOG.md) · [Руководство на русском](GUIDE.ru.md)

![Recap](recap.png)

Recap records a conversation on two tracks and transcribes it on your Mac. No recognition server or account is required.

## Quick start

You need:

- a Mac with Apple Silicon and macOS 15 or later
- Apple Command Line Tools
- Rust 1.86 or later
- CMake

Download the source and create the local signing certificate. Do this once per Mac:

```bash
git clone https://github.com/andrewkoltsov/recap.git
cd recap
./signing.sh setup
```

Then build and install the app:

```bash
./build.sh
./install.sh
```

Open Recap from Applications and continue with [First launch](#first-launch).

### Without write access to /Applications

If your account cannot write to `/Applications`, `install.sh` says so and changes nothing. Do not use `sudo`. Install into the Applications folder in your home folder instead:

```bash
mkdir -p ~/Applications
RECAP_APPS=~/Applications ./install.sh
```

Then open Recap from that folder. Use the same `RECAP_APPS` value for every update, and keep only one installed copy of Recap.

## Interface language

The **Language** menu offers System, English and Русский. By default, Recap follows the first preferred language in macOS: Russian gets the Russian interface, any other language gets English. The choice is saved in `~/Library/Application Support/Recap/ui-language`. The menu changes without a restart, and a recording in progress continues.

Headings and track labels in a new transcript use the interface language at the moment transcription starts. The speech itself stays in the language of the conversation. Existing files are not rewritten. **Analyze in Codex** and **Copy for Chat** ask for a summary in the language selected when you click. macOS itself determines the language of permission dialogs and some technical messages.

## Version and build

Open **Permissions & Help**. The version and build number are shown there and in **How Recap Works**, Recap's About window. This guide describes version 0.5.3, build 503. The build number is derived from the version, so rebuilding the same version does not change it.

## Updating from source

Get the latest source first, whichever method you use below. In your existing clone, on the `main` branch, run:

```bash
git pull --ff-only
```

Then build the app with `./build.sh`, stop any recording, quit Recap from its menu and run `./install.sh`. You do not need to delete the data folder. The script checks that the build is signed by your local certificate, and replaces `/Applications/Recap.app` if the installed version has the same signer. If installation is interrupted, the previous version is put back or kept in a folder whose path is printed. Building alone does not change the installed app.

Or, after `git pull --ff-only`, run `./dev.sh`, which builds and installs in one step. If Recap is running, the script waits until you quit it and the transcription process has ended, then installs the build. It never quits Recap for you. Press Ctrl+C to stop waiting: the build stays in `build/`. If another build replaces the file during the wait, nothing is installed.

If Recap is installed in `~/Applications`, set the folder in either method: `RECAP_APPS=~/Applications ./install.sh` or `RECAP_APPS=~/Applications ./dev.sh`. The same checks then apply to `~/Applications/Recap.app`.

`build.sh` and `dev.sh` take no arguments. The output always goes to `build/`, which must not be a symbolic link. Apps there that are not Recap builds are not deleted.

## First launch

1. Open the installed Recap.app from Applications. Recap lives in the menu bar under a waveform icon. If there is little room and the icon is hidden, open the same Recap.app again from Finder. The menu opens and the recording state does not change.
2. Open **Models**. On a clean Mac, choose **Download Q8_0** under Parakeet Ultra and confirm the size. If Ultra is already in the standard Hugging Face cache, Recap makes its own verified copy at launch. This needs no network, and the source app's files stay in place.
3. Wait for the SHA-256 check. The menu then shows the name of the active model and a checkmark. You can now work offline.

| Model | Size | Use |
|---|---:|---|
| Parakeet Ultra Q8_0 | 740,363,168 bytes, 706.1 MiB | Recommended for mixed Russian and English |
| Parakeet TDT 0.6B v3 Q8_0 | 739,508,576 bytes, 705.3 MiB | A second model for comparison |

A download starts only after you confirm and runs in the background. Hugging Face and its CDN see your IP address and the file request. The request contains no audio or transcripts. Progress is shown in **Models**. During a recording, the menu bar shows the recording icon instead. You can cancel a download or retry it after an error. A retry starts the transfer from the beginning. Incomplete files are not installed.

A successful download or import selects the new model. To switch, click the **On This Mac** row under an installed model. The choice is saved. A transcription already in progress finishes with the previous model.

Models are stored in `~/Library/Application Support/Recap/Models/`. Recap supports files from pinned GGUF revisions. The old ONNX format was removed in 0.1. Recap checks installed files in the background at launch. To transfer a model without a network, quit Recap and copy the GGUF listed in the [license audit](../Recap-LICENSE-AUDIT.md) to this folder under its original name. Then launch Recap and wait for the check. You can record before a model is installed. The recording waits in the queue for transcription.

## Recording a call

- **Start.** Tell the participants and get their consent. Choose **Start Recording** or press ⇧⌥⌘R (Shift + Option + Command + R). The first time, allow Recap to use the microphone and Screen & System Audio Recording. Video is not saved. If macOS offers to restart the app, do so and start the recording again. You can check access under **Permissions & Help**.
- **Recording state.** A waveform with a red dot means that Recap is recording. The timer appears beside it if there is room. Otherwise, the icon stays as wide as the normal waveform. The recording time is always in the menu. Only the halo pulses, and the dot is still when Reduce Motion is on. The purple macOS indicator is separate.
- **Stop.** Click the waveform with the red dot and choose the first item, **Stop Recording**, or press ⇧⌥⌘R again. If another app uses the shortcut, use the menu. If you have already stopped the capture through macOS, Recap closes both tracks and queues them. Do not press the shortcut as well: after a stop, it starts a new recording.
- **Sleep.** While recording, Recap keeps an idle Mac from going to sleep. Closing the lid or choosing Sleep still ends the recording. Recap saves what was recorded, queues it for transcription and shows a “Recording Interrupted” message. Recording does not resume after waking, so start a new one.
- **Missing audio.** A yellow sign beside the timer, or a yellow waveform without a timer, means that one track has received no data for more than six seconds. The recording continues. Check both tracks in the menu. The system sometimes sends no data during silence. Try Recap before an important call.
- **What is recorded.** Muting yourself in Zoom does not mute Recap. It records sound from all apps, including notifications. Protected audio may be unavailable. Headphones help reduce echo.
- **After a stop.** The red dot disappears. A percentage appears beside the waveform during transcription, and a green dot when it is finished. The green dot disappears after you open the menu. An orange dot means an error, and a gray dot means that a recording is starting or stopping. You can start the next call right away.

The labels “Me” and “Others” stand for the microphone and the Mac's sound. Telling the other voices apart is a separate option, described below. Timestamps are approximate. Quality may drop with noisy speech, at block boundaries and when people interrupt each other.

## Files and history

The last successful transcript is available at `~/Library/Application Support/Recap/latest.md`. You can ask an assistant that can read local files to analyze it. The link is created after the first successful transcription. If you move the latest recording to the Trash from the Recap menu, the link points to the previous finished transcript. If none are left, Recap removes the link.

In **History** you can open the files of each conversation, retry a failed transcription, transcribe a conversation again with another installed model, or move a recording to the Trash. A new transcription keeps the previous text in the same folder. Recap remembers the model and the speaker separation setting selected when the repeat transcription was queued. While your own command is analyzing a conversation, it cannot be moved to the Trash or transcribed again from the menu.

`~/Library/Application Support/Recap/Calls/` holds a folder for each conversation, with mic.wav, system.wav, the date, transcript.md and hidden .parts fragments. Recap processes the two tracks separately in blocks of up to 32 seconds and merges the phrases by time. When recovering from a crash, it processes the saved data. It does not resume recording by itself.

The two WAV files are 16 kHz, 16-bit mono and together take about 230 MB per hour. Recap has no automatic deletion and no encryption of its own. To delete a recording together with its fragments, delete its whole folder after processing.

## Choosing where analysis goes

Choose the target in the **Analysis** menu.

| Target | What happens | What the program receives |
|---|---|---|
| Codex | A draft opens and you send it | The prompt and the file path |
| Claude Code | A terminal opens with a draft and you send it | The prompt and the file path |
| ChatGPT | The text is copied, chatgpt.com opens and you paste it | The whole transcript |
| Your command | Runs at once, and the answer is saved in analysis.md | The whole transcript |

**Codex and Claude Code.** When you choose to analyze, Recap immediately passes a link with the prompt and the absolute path to transcript.md to the app that handles it. That app therefore has the prompt and path before you send the draft. The link does not contain the conversation text. Check the draft and send it yourself. The client can then read the file and process its contents according to its settings.

**ChatGPT.** Recap copies the prompt and the whole transcript to the clipboard before you paste or send anything. Other apps may be able to read the clipboard. If Universal Clipboard or a clipboard manager with sync is on, the text may also reach your other devices or the sync service.

**Copy for Chat** copies only the prompt and file path, not the conversation text. The same clipboard cautions apply.

Your command receives the prompt and the transcript on standard input. The file path is in the `RECAP_TRANSCRIPT` variable. For a local model, you could use `ollama run MODEL`. The command runs with your user's rights and can read files and access the network. Only use commands you trust. Recap uses an undocumented macOS function to have the command's permissions handled separately. If the function is unavailable, Recap refuses to run the command.

The Claude Code option needs an app registered on this Mac to open `claude-cli://` links. If there is none, Recap shows an error. Running `claude` in a terminal and sending a message may set this up, but Recap cannot guarantee it. You can use **Copy for Chat** instead and paste the prompt into Claude Code.

## Echo and other speakers

Without headphones, the microphone also records the Mac's sound. By default, Recap removes nothing. To remove the repeats, tick **Echo suppression** in the menu. The choice is saved and applies to new and repeat transcriptions, including **Transcribe Again**.

> **Warning:** Echo suppression uses fuzzy matching and may remove a similar phrase with a different meaning. Removed phrases are saved in echo.md beside the transcript. Check that file when the wording matters.

The tracks are recognized separately, so Recap looks for approximate matches between words spoken at almost the same time, and only acts if a recording has several such repeats. The filter tries to keep phrases that differ in negations, numbers, dates or names. If the setting is off, an old echo.md is deleted at the next transcription. Audio files are not changed. If you talk at the same time as someone on speakers, some of your words may not be recognized, so headphones are more reliable.

To tell other voices apart, choose **Download Voice Separation** (132.9 MiB) in **Models**. The transcript then shows “Speaker 1”, “Speaker 2” and so on, up to four. The feature is experimental and may merge similar voices. You can turn it off in the same menu without deleting the model. To apply it to an old recording, choose **Transcribe Again**. This optional model is under the NVIDIA Open Model License.

## Microphone and disk space

If macOS switches to another microphone during a recording, Recap follows it. If that fails, a warning appears in the menu.

Starting a recording requires 500 MB of free space. If less than 200 MB is left during a recording, Recap stops it and saves what has been recorded.
