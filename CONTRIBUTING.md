# Contributing

Bug reports, ideas and small, focused pull requests are welcome. For a larger change, open an issue first.

**Never share recordings, transcripts or recording folders**, even your own. Use synthetic speech or made-up text. Report vulnerabilities as described in [SECURITY.md](SECURITY.md).

## Check your change

You need the build tools listed in the [README](README.md#requirements), rustfmt, Clippy and Python 3.11 or later.

```bash
bash ci.sh
```

CI runs the same script with Rust 1.86.0. It downloads Rust packages, but no models. It replaces the contents of `build/` with a throwaway build that `install.sh` refuses, so run `./build.sh` again before installing.

If you change transcription, also run `./test.sh` with an installed model. See [Tests](README.md#tests).

## Update the pictures

The menu bar icon and the app icon share one mark, `RecordingFace.mark` in `Indicator.swift`. If you change the mark or `Icon.swift`, redraw the app icon first, because the pictures in `docs/` include it:

```bash
mkdir -p build/Recap.iconset
swiftc Indicator.swift Icon.swift -o build/icon && build/icon build/Recap.iconset
iconutil -c icns build/Recap.iconset -o Recap.icns
```

If you change the menu or either icon, redraw the pictures in `docs/`:

```bash
mkdir -p build
swiftc Indicator.swift Preview.swift -o build/indicator-preview && build/indicator-preview docs/indicator.png
swiftc Indicator.swift Language.swift DocsPreview.swift -o build/docs-preview && build/docs-preview docs
```

This writes `indicator.png`, `recap.png`, `recap-ru.png` and `social.png`. They are synthetic previews with made-up content. Do not replace them with screenshots of real conversations.

## Keep in mind

- Interface text needs both English and Russian, in `Language.swift`.
- `src/echo.rs` is not formatted with rustfmt. Do not reformat it. `cargo fmt` would, so format other files with `rustfmt --edition 2021 <src/FILE.rs`, which prints the result.
- The version is set in `Cargo.toml`, and `Cargo.lock` must match.
- Avoid new dependencies. If one is needed, explain why and update the license inventory with `audit.py`.
- If a change affects what is stored, copied or sent, update [PRIVACY.md](PRIVACY.md).

Contributions are accepted under the [MIT License](LICENSE).
