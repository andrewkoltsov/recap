# Changelog

## 0.5.3

- The app and menu bar now share a bracket and waveform icon. The illustrated guides show the new design.
- Quitting while Recap waits for permission no longer asks you to stop a recording that has not started. Active recordings still require confirmation.
- The installer explains how to install in `~/Applications` without administrator access.
- Both guides explain how to update a per-user installation and what happens when the Mac goes to sleep.

## 0.5.2

- The version and build number are shown under **Permissions & Help** and in **How Recap Works**, in English and Russian.
- New `ci.sh` runs the formatting, lint, build, test and license inventory checks that need no model. It has passed locally and on GitHub Actions.
- `build.sh` cleans up its temporary directory on exit. The update instructions now include `git pull --ff-only`.
- Added a privacy description, security reporting instructions, a contributing guide, and issue and pull request templates. The README and the Russian guide are revised.
- Added an English guide. The license audit and the older changelog entries are now in English.
- `.gitignore` also covers recordings, transcripts, models and signing keys.
- Recording, transcription and third-party dependencies are unchanged.

## 0.5.1

- Echo suppression is now a checkbox in the menu and is off by default. The choice is saved and applies to every new transcription, retries and Transcribe Again included. Cached words are reused, and an old echo.md is removed when the setting is off. The audio is never changed.
- When the checkbox is on, the echo filter uses fuzzy matching and can remove a similar phrase with a different meaning. Removed phrases are saved in echo.md. The checkbox tooltip says so in both languages.
- `build.sh` takes no arguments and always writes to `build/`. It rejects symbolic links there and never deletes an app that is not a Recap build.
- `install.sh` accepts only builds signed by your local Recap certificate and replaces only an app with the same signer. It unpacks the archive separately from the backup, refuses when it cannot tell whether Recap is running, and puts the previous app back, or keeps it, if it is interrupted.
- Fixed the `install.sh` error shown when Recap is running: the exit code 3 is no longer printed at the end of the message. The script still exits with code 3.
- New `dev.sh` builds and installs. If Recap is running, it waits until Recap and its worker have ended, and Ctrl+C cancels the wait. It never quits Recap, and installs nothing if another build has replaced its own.
- The quit test waits until the command really ignores SIGTERM and checks that it has ended.

## 0.5.0

- `install.sh` puts a build into Applications. It refuses throwaway builds and never replaces a running Recap.
- The echo filter keeps a phrase that differs in a negation, number, date or name, and short replies that are not simultaneous.
- A new microphone gets its own retry budget when the default input changes.
- Queued retranscriptions remember the model and speaker setting across restarts.
- Quitting waits for recording and analysis cleanup, and a restart of the Mac continues afterwards. New transcription work waits until the next launch.
- Recap protects recordings during command analysis and updates latest.md when a recording moves to the Trash.

## 0.4.0

- The recording follows the default microphone when it changes during a call. Not yet tested on a live call.
- A finished recording can be transcribed again with another installed model. The old transcript is kept.
- Errors no longer show log lines of the native library. The full log is saved as worker.log in the recording folder.
- Recap checks free disk space before and during a recording. Recordings can be moved to the Trash from the menu.
- The Analysis menu chooses where transcripts go: Codex, Claude Code, ChatGPT or your own command.
- The version is set only in Cargo.toml. main.swift is split into smaller files.
- Without headphones the microphone also records the Mac. These repeats are now removed from the transcript and saved in echo.md.
- Experimental and optional: other speakers are numbered by voice. It needs a separate 133 MiB model.
- Recap's own code is under the MIT License.

## Earlier versions

### Fix in 0.3.5

The recording icon no longer flickers next to the notch. The macOS capture indicator sits to the left of Recap if both fit, and otherwise to the right, which leaves Recap less room. In 0.3.4 this made the timer appear and disappear every second. Recap now reserves space for the indicator and does not bring the timer back until there is noticeably more room. The menu test checks this on a model of the menu bar.

### Changes in 0.3.4

The waveform is always visible, and a dot on top of it shows the state: red for recording, green for a finished transcript, orange for an error, gray while a recording starts or stops. The timer is shown only if it fits. Without it, the recording icon is as wide as the normal waveform. Recap checks whether macOS has actually shown the icon and drops the timer if the system has hidden the icon near the notch. The Stop Recording menu item again shows a white square in a red circle.

### Change in 0.3.3

macOS adds its own indicator to the menu bar during a recording. On a Mac with a notch it pushed the wide Recap icon aside, and the system hid the icon completely. Recap now measures the space from the right edge of the icon to the notch and picks the fullest view that fits: waveform, dot and timer, then dot and timer, then the dot alone. The view changes only after the position has settled. The missing audio warning is visible in every view. If there are too many other icons on the right, macOS may hide even the dot. In that case, hold ⌘ and drag Recap further right.

### Change in 0.3.2

Up to and including 0.3.1, the ad hoc signature changed with every build. macOS treated each new build as a different app and asked for access again, even though the switch in Settings was on. All builds are now signed with one local certificate. Moving to 0.3.2 requires granting access once more: quit the old version, remove Recap with the “−” button under Screen & System Audio Recording, then open 0.3.2, start a recording and allow access. App features did not change.

### Fix in 0.3.1

While version 0.3 was being tested, macOS remembered the hidden state of the test icon and applied it to normal launches. In 0.3.1 the regular and test icons save their state under different names, and Recap explicitly shows the icon on a normal launch. The test menu, stop handling and restored visibility on a normal launch were checked again in 0.3.1 on a Mac with a notch.

### Tested in 0.3

An isolated AppKit test covered the first menu item and its action, VoiceOver labels and tooltips, language switching, button sizes, the mode without animation, the missing audio warning, and the dot disappearing after a stop. The test uses a hidden button and checks the shortcut in the menu without registering global keys. Preview.swift draws both themes with the native indicator code.

StopTests.swift simulates normal and external stops, repeated notifications and errors. Only userStopped in the ScreenCaptureKit domain counts as a normal external stop. The test checks that the WAV files are closed and counts the stopCapture calls. The AppKit test separately checks the queue and the error indicator. test.sh passes synthetic audio through the converter and simulates an external stop before recognition. These tests do not capture real audio or operate the macOS system indicator.

The menu test uses a temporary profile, switches between the System, English and Russian settings, rereads the choice from disk, and checks history dates, errors, the model menu, recording tooltips and Codex instructions. It simulates a recording with empty tracks and does not start a capture. test.sh separately checks the headings, both source labels, matching text for mixed speech, and Rust messages in both languages. Testing both models requires running test.sh once for each. The app passes the interface language to the child process in RECAP_LANGUAGE. It is not passed to speech recognition.

Version 0.3 also rechecked rejection of files with a wrong size or SHA-256, the recovery queue, model switching, and synthetic speech on previously obtained, verified GGUF files. The large files were not downloaded again.

### Downloads and recognition in 0.1

The following passed in a separate profile: importing Ultra, a full HTTPS download of v3 with SHA-256 verification, canceling a transfer, rejection of a wrong size and hash, reopening, and switching models. For Ultra, the address, server headers and local file were compared, without another full download. Both models recognized RU, EN, PL and a mixed phrase offline. Ultra returned «Давай проверим pull request и запустим integration tests перед релизом» (“Let's check the pull request and run the integration tests before the release”). V3 capitalized “Integration Tests”.

The menus, ⇧⌥⌘R registration, synthetic buffers, processing of a 41-second sample in parts, and draft URL creation were checked. Real recording, macOS permissions, routing to headphones and opening a chat were not tested.
