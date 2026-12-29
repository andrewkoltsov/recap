# Privacy

This describes what Recap 0.5.2 does, based on its source code. Recap has no account, analytics, telemetry or update check. Recording and transcription happen on your Mac. A conversation leaves Recap only through an action you choose, described under [Analysis](#analysis).

## What is recorded

Recap records your microphone and the sound of all other apps, including notifications. It uses the macOS screen capture interface for the sound, and does not save images or video. Muting yourself in a call app does not mute Recap. Get everyone's consent first.

## Files on your Mac

Everything is in `~/Library/Application Support/Recap/`. Files are created with access for your macOS user only. Recap does not encrypt them, so other programs running as you may be able to read them, and backups may include them.

| Location | Contents |
|---|---|
| `Calls/<recording>/` | The two WAV tracks, date, transcripts (older versions included), recognized fragments in `.parts`, and, when they apply, `echo.md`, `no-speech.md`, `analysis.md`, `error.txt` and `worker.log` |
| `latest.md` | A link to the latest transcript |
| `Models/` | Downloaded models and the model choice |
| `AnalysisTemporary/` | Working files of your own analysis command |
| `analysis-command`, `analysis-target`, `echo-suppression`, `ui-language` | Settings, as plain text |

macOS preferences also store whether you have seen the introduction and confirmed the consent reminder.

Recording folders in `Calls/` have no expiry: Recap keeps them until you remove them. Within a folder, transcribing again keeps the audio and earlier transcripts, but can replace or remove `echo.md`, `error.txt` and `worker.log`. Temporary analysis files are deleted, as described under [Your own command](#your-own-command).

**Move to Trash** moves one recording folder, which stays in the Trash until you empty it. Text you copied, sent or saved elsewhere is not affected.

## Network

Recap itself connects to the network only to download a model, after you confirm. The request goes to Hugging Face and its download servers. They see your IP address, the requested file and the standard technical details of a macOS request, such as the app and system version. No audio or transcript is sent, and cookies are not stored.

Recap can also copy models from the local Hugging Face cache, `~/.cache/huggingface/hub`, without using the network. Only Parakeet Ultra is copied automatically, at launch, if it is not installed yet. Other cached models are copied only when you ask for them in the **Models** menu.

## Analysis

Nothing is handed over until you choose it in the menu. The handoff then happens at once, before you send anything in the other app.

| Choice | What Recap hands over immediately | What you do next |
|---|---|---|
| **Codex** | A `codex://` link with the prompt and the full path of the transcript, opened with the Codex app | Review and send the draft |
| **Claude Code** | A `claude-cli://` link with the prompt, the full path of the transcript and its folder, opened with the app macOS has registered for such links | Review and send the draft |
| **ChatGPT** | The prompt and the whole transcript, on the clipboard. Recap then opens `https://chatgpt.com/` with nothing added to the address | Paste and send it |
| **Your command** | The prompt and the whole transcript, on standard input | Nothing. The command is already running and can use the network |
| **Copy for Chat** | The prompt and the full path of the transcript, on the clipboard. Not the conversation | Paste it where you want |

For Codex and Claude Code, the link does not contain the conversation, and Recap only asks for a draft. The receiving app has the prompt and path as soon as the link opens. Recap cannot guarantee what that app does with them, or whether it reads the file or uses the network before you press Send.

A full path contains your macOS user name. What Codex, Claude Code, ChatGPT or another service does with the text is governed by that service's terms and your settings there.

### Clipboard

Recap replaces the clipboard contents and does not clear them afterwards. As soon as the text is copied, other apps and clipboard managers may read it, and Apple's Universal Clipboard or another sync tool may send it to other devices. This can happen before you paste or send anything. With the ChatGPT choice, that text is the whole conversation. Copying something else later does not remove copies already made.

### Your own command

- It runs in `/bin/zsh` as a login shell, so your shell startup files run too. It starts in the recording folder, as your user, and can read your files and use the network. Only use commands you trust.
- It gets `RECAP_TRANSCRIPT` with the path of the transcript, and a few basic variables such as `HOME`, `PATH` and `LANG`. Other variables from Recap's environment are not passed on.
- The command is saved as plain text, and other programs may see it in the process list while it runs. Do not put passwords or API keys in it.
- Its output is saved as `analysis.md` in the recording folder. If it fails, the end of its error output is shown in a message.
- The temporary input is deleted once the command has started, and the other temporary files when it ends. Leftovers from a crash are removed at the next launch.
- macOS handles its permissions separately from Recap's, so it does not inherit microphone or screen recording access. This relies on an undocumented macOS function. If that is unavailable, Recap does not run the command.

## Logs

Recap sends no logs or crash reports. If transcription fails, `worker.log` and `error.txt` are saved in the recording folder. They can contain file paths, so read them before sharing. macOS may create its own crash reports, and your system settings decide whether those go to Apple.

## Asking for help

Do not attach recordings, transcripts or whole recording folders to an issue. Describe the problem, or reproduce it with made-up speech.
