# Recap 0.5.3 • third-party license audit

30 December 2026 · macOS arm64 · build 503 · Rust 1.86.0

**Conclusion.** For the configuration examined, no requirement was found to release all of Recap's own code under the license of a dependency. The app and the source archive include license texts and attribution. Model weights are distributed separately by their publishers. Since 0.4.0, Recap's own code has been under the MIT License, see [LICENSE](LICENSE). This is a technical review of a specific version, not a legal guarantee.

## Changes in 0.5.3

The menu bar and app icons now share a mark drawn with AppKit and Core Graphics. No third-party artwork was added. Dependencies, model sources and license terms are unchanged from 0.5.2. The earlier manual review was not repeated.

## Changes in 0.5.2

Third-party dependencies, their versions and the model sources are unchanged. This release changes the version display, project checks and documentation. The local CI run for this version passed, including audit.py, which covered 21 registry packages, 19 of them active in the target tree, and 244 rlib input objects in the link map. The manual license and provenance checks from earlier versions were not repeated, and no new legal review was performed.

## Changes in 0.5.1

Third-party dependencies and their versions did not change. Only local echo suppression, tests and the build changed. No new legal review was performed.

## Changes in 0.5.0

Third-party dependencies and model sources did not change in this local build. The package inventory and notices were checked with audit.py. The full legal audit was not repeated. The code that runs a user command, introduced in 0.4.0, depends on undocumented macOS system functions in ShellTask.swift. Recap uses them so that the command does not inherit its microphone and screen recording access. Such functions are not accepted in the App Store and may stop working in a future macOS. If they are missing, Recap does not run the command, and everything else keeps working.

## Changes in 0.4.0

Recap's own code was placed under the MIT License. New features use standard macOS APIs, including CoreAudio. An optional download of the Sortformer model, under the NVIDIA Open Model License, was added. The third-party components in the build and their versions did not change. The full audit was not repeated.

## Changes in 0.3.5

Only the choice of recording icon width changed. Cargo.lock, third-party components and license terms did not change. The full audit was not repeated.

## Changes in 0.3.4

Recap's own code draws the icon in all states, and a visibility check was added. Standard macOS APIs are used. Cargo.lock, third-party components and license terms did not change. The full audit was not repeated.

## Changes in 0.3.3

The adaptive width of the recording icon uses Recap's own code and standard AppKit APIs. Cargo.lock, third-party components and license terms did not change. The full audit was not repeated.

## Changes in 0.3.2

Only the build signature, version number and documentation changed. Cargo.lock, third-party components and license terms did not change. The full audit was not repeated.

## Changes in 0.3.1

Standard AppKit APIs restore the icon's visibility and reopen the menu. No third-party libraries or resources were added. Package checksums, the target tree, the link map and the notices were checked again in 0.3.1. The set of third-party components and the license terms did not change.

## Changes in 0.3

Recap's own code in Indicator.swift draws the recording waveform, dot and warning. The pulse uses the system Core Animation framework (QuartzCore). Preview.swift draws a sample of the same indicator. No font files or external graphics were added. The stop handling fix uses the existing ScreenCaptureKit.

The recap-core version became 0.3.0. Cargo.lock, the target tree, package checksums and the link map were compared. The map lists 243 input objects from rlib files. Third-party dependencies, their versions, the GGUF sources and the original license texts did not change. The version in Notices.txt and the root of the Cargo tree were updated. Original notices are supplied untranslated.

## What is distributed

| Layer | Contents and result |
|---|---|
| Source archive | Swift, Rust, Cargo.lock, scripts, Recap's own icon Recap.icns and its generator Icon.swift, notices and this report. Cargo package sources, SDKs and models are not included. |
| Recap.app | The Recap and recap-core executables. Static parts of Rust, transcribe.cpp and ggml, including the CPU backend and embedded Metal shaders. macOS provides the system libraries. Contents/Resources holds Notices.txt and licenses/. |
| Downloaded by the user | Two speech recognition models and an optional speaker separation model, in GGUF Q8_0 format. Recap requests pinned Hugging Face revisions and checks size and SHA-256. The distribution contains only short Git LFS text pointers, LICENSE and NOTICE files. |
| Removed in 0.1 | transcribe-rs, ort, ort-sys and static ONNX Runtime. They are absent from the current Cargo.lock, tree and link map. Both speech recognition models run through transcribe.cpp. The old ONNX fallback format is no longer supported. |

## Rust and scope of the review

The checksums of all 21 .crate archives were compared with Cargo.lock, and the SPDX expressions in the manifests were compared with the bundled LICENSE, COPYING and UNLICENSE files. The target tree has 19 external packages: five normal dependencies and 14 build dependencies and procedural macros. Two more packages appear only in the lock file. These figures exclude recap-core itself. “Normal” reflects the Cargo graph. A package does not necessarily have its own object section after optimization.

The inventory, with URLs, versions, SHA-256 values and license file names, is in licenses/cargo.csv. The graph is saved in licenses/cargo-tree.txt. The list of input objects from the link map, without user paths, is in licenses/worker-objects.txt. These files are in both the app and the source archive. [cargo tree documentation](https://doc.rust-lang.org/cargo/commands/cargo-tree.html).

| Package and primary source | Version | Role | SPDX |
|---|---|---|---|
| [cc](https://crates.io/crates/cc/1.16.0) | 1.16.0 | build / macro | MIT OR Apache-2.0 |
| [cmake](https://crates.io/crates/cmake/0.1.58) | 0.1.58 | build / macro | MIT OR Apache-2.0 |
| [find-msvc-tools](https://crates.io/crates/find-msvc-tools/0.1.18) | 0.1.18 | build / macro | MIT OR Apache-2.0 |
| [itoa](https://crates.io/crates/itoa/1.0.19) | 1.0.19 | build / macro | MIT OR Apache-2.0 |
| [log](https://crates.io/crates/log/0.4.35) | 0.4.35 | normal | MIT OR Apache-2.0 |
| [memchr](https://crates.io/crates/memchr/2.8.4) | 2.8.4 | build / macro | Unlicense OR MIT |
| [proc-macro2](https://crates.io/crates/proc-macro2/1.0.112) | 1.0.112 | build / macro | MIT OR Apache-2.0 |
| [quote](https://crates.io/crates/quote/1.0.47) | 1.0.47 | build / macro | MIT OR Apache-2.0 |
| [serde](https://crates.io/crates/serde/1.0.230) | 1.0.230 | lock file only | MIT OR Apache-2.0 |
| [serde_core](https://crates.io/crates/serde_core/1.0.230) | 1.0.230 | build / macro | MIT OR Apache-2.0 |
| [serde_derive](https://crates.io/crates/serde_derive/1.0.230) | 1.0.230 | lock file only | MIT OR Apache-2.0 |
| [serde_json](https://crates.io/crates/serde_json/1.0.157) | 1.0.157 | build / macro | MIT OR Apache-2.0 |
| [shlex](https://crates.io/crates/shlex/2.0.1) | 2.0.1 | build / macro | MIT OR Apache-2.0 |
| [syn](https://crates.io/crates/syn/3.0.10) | 3.0.10 | build / macro | MIT OR Apache-2.0 |
| [thiserror](https://crates.io/crates/thiserror/2.0.24) | 2.0.24 | normal | MIT OR Apache-2.0 |
| [thiserror-impl](https://crates.io/crates/thiserror-impl/2.0.24) | 2.0.24 | build / macro | MIT OR Apache-2.0 |
| [transcribe-cpp](https://crates.io/crates/transcribe-cpp/0.6.0) | 0.6.0 | normal | MIT |
| [transcribe-cpp-sys](https://crates.io/crates/transcribe-cpp-sys/0.6.0) | 0.6.0 | normal | MIT |
| [transcribe-cpp-types](https://crates.io/crates/transcribe-cpp-types/0.6.0) | 0.6.0 | normal | MIT |
| [unicode-ident](https://crates.io/crates/unicode-ident/1.0.27) | 1.0.27 | build / macro | (MIT OR Apache-2.0) AND Unicode-3.0 |
| [zmij](https://crates.io/crates/zmij/1.0.23) | 1.0.23 | build / macro | MIT |

Where a license offers a choice with OR, the MIT branch can be used. The AND in unicode-ident means that Unicode-3.0 must also be observed. Notices.txt keeps both offered licenses where they were supplied together. For [MIT](https://opensource.org/license/mit), keep the copyright notices and permission terms. For [Unicode](https://www.unicode.org/license.txt), keep the copyright and permission notice. When relying on [Apache 2.0](https://www.apache.org/licenses/LICENSE-2.0), pass on the license text, keep applicable notices and NOTICE files, and mark modified files when distributing them. Including a license text in the app does not change the license of Recap's own code.

**Rust standard library.** The link map also shows std, alloc, core, panic_unwind, addr2line, gimli, object, rustc_demangle and compiler_builtins. The official Rust 1.86 COPYRIGHT-library.html is kept as licenses/Rust-library.html, together with MIT, BSD-2-Clause, Unicode, Apache 2.0 and the LLVM exception. For compiler_builtins 0.1.146 in particular, the combined MIT and Apache with LLVM exception terms matter. The full Rust document also covers other platforms. It mentions fortanix-sgx-abi, under MPL, and r-efi, with an LGPL alternative. Neither was found in the macOS map. Update this snapshot when the toolchain changes. [Rust](https://github.com/rust-lang/rust/blob/1.86.0/COPYRIGHT), [compiler_builtins](https://crates.io/crates/compiler_builtins/0.1.146), [LLVM exception](https://llvm.org/LICENSE.txt).

## Native code

The review covered the transcribe-cpp-sys 0.6.0 snapshot from Cargo, its .cargo_vcs_info.json, CMakeCache, transcribe-link.json, source headers and the link map. The build contains libtranscribe.a, libggml.a, libggml-base.a, libggml-cpu.a and libggml-metal.a. The native objects are packed into a Rust rlib. The system Accelerate framework is enabled. OpenMP, a separate BLAS and dynamic plugins are disabled. otool -L alone would not reveal the static components.

| Component | Version or origin | Treatment |
|---|---|---|
| [transcribe.cpp](https://github.com/handy-computer/transcribe.cpp/blob/fcdf11ce393741db1bf7a84c9d3b6d74c6684866/LICENSE) | 0.6.0, fcdf11ce393741db1bf7a84c9d3b6d74c6684866 | MIT. The license text and [project notices](https://github.com/handy-computer/transcribe.cpp/blob/v0.6.0/THIRD-PARTY-LICENSES.md) are included. |
| [ggml](https://github.com/handy-computer/transcribe.cpp/blob/v0.6.0/ggml/UPSTREAM) | 2ca32666e16586ff4e8008b8c92f2e534b8e4f51 with six patches by the publisher | [MIT](https://github.com/handy-computer/transcribe.cpp/blob/v0.6.0/ggml/LICENSE). The pin is saved in licenses/sources/ggml-pin. |
| [miniz](https://github.com/richgel999/miniz/blob/3.1.1/LICENSE) | 3.1.1, d10b03cc73475af673df40f06e5cefd1d5f940d9 | MIT is included with the RAD, Valve, Rich Geldreich and Tenacious notices. The historical public domain statement was not relied on. |
| [Silero VAD](https://github.com/handy-computer/transcribe.cpp/blob/v0.6.0/src/third_party/silero_vad/UPSTREAM) | 6.2.3, port of the segmentation code | MIT. The text is kept. No Silero weights are included. |
| [llamafile SGEMM](https://github.com/handy-computer/transcribe.cpp/blob/v0.6.0/ggml/src/ggml-cpu/llamafile/sgemm.cpp) | embedded version, Mozilla Foundation 2024 | The MIT permission notice from the file header is included. |
| [YaRN](https://github.com/jquesnelle/yarn/blob/master/LICENSE) | adaptation for CPU and Metal, Quesnelle and Peng | MIT. The text and attribution are included. |
| [llama.cpp](https://github.com/ggml-org/llama.cpp/blob/master/LICENSE) and Unicode | tokenization algorithms and table excerpts, noted in [transcribe-unicode.h](https://github.com/handy-computer/transcribe.cpp/blob/v0.6.0/src/transcribe-unicode.h) | MIT and Unicode-3.0. Both notices are included. |
| [SLEEF](https://github.com/handy-computer/transcribe.cpp/blob/v0.6.0/src/arch/nemotron3_diar/torch_logf.h) | adaptation for Nemotron, Naoki Shibata and contributors | Attribution and [Boost 1.0](https://www.boost.org/LICENSE_1_0.txt) are included. |
| [Arm optimized routines](https://github.com/ARM-software/optimized-routines/blob/v23.01/math/v_expf.c) | origin noted in [vec.h](https://github.com/handy-computer/transcribe.cpp/blob/v0.6.0/ggml/src/ggml-cpu/vec.h) | The MIT branch is used. The [text and attribution](https://github.com/ARM-software/optimized-routines/blob/master/LICENSE) are included. |

The table also lists components whose functions Recap does not call directly. The upstream Phonon converter file is not part of the native build. The code borrowed from OpenVINO in vec.h is guarded by an ARM SVE condition, and that branch is not used in the current Apple Silicon configuration. Repeat the audit when building for other architectures, adding backends or publishing the full vendored tree.

## Weights and attribution

The publishers of both speech recognition models specify [Creative Commons Attribution 4.0](https://creativecommons.org/licenses/by/4.0/legalcode.en). Both versions have separate NOTICE files describing changes. Users can read the original texts under **Models → Credits and Licenses**. When passing on copies, keep the attribution, license link, source references, change notices and warranty disclaimers. Mark any new changes, do not imply that the publishers endorse the product, and do not restrict the rights the license grants. These terms apply to the models. They do not automatically license Recap's own code.

**Parakeet Ultra.** [NVIDIA Parakeet TDT 0.6B v3](https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3) → [Moondream fine-tune, 73175eb](https://huggingface.co/moondream/parakeet-ultra) → [GGUF by handy-computer](https://huggingface.co/handy-computer/parakeet-ultra-gguf/tree/a1539be1b849ea7463b88343e5277b373d0c4ea9). [NOTICE](https://huggingface.co/handy-computer/parakeet-ultra-gguf/blob/a1539be1b849ea7463b88343e5277b373d0c4ea9/NOTICE) and [LFS pointer](https://huggingface.co/handy-computer/parakeet-ultra-gguf/raw/a1539be1b849ea7463b88343e5277b373d0c4ea9/parakeet-ultra-Q8_0.gguf).

- parakeet-ultra-Q8_0.gguf · 740,363,168 bytes
- SHA-256 007a59761e9258779f189df396b50d12b83bb5b79e66df4b955c230d2f2a0a59

**Parakeet TDT 0.6B v3.** [NVIDIA, 6d590f7 according to NOTICE](https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3) → [GGUF by handy-computer](https://huggingface.co/handy-computer/parakeet-tdt-0.6b-v3-gguf/tree/d8d8c32cb2017c57e5307767343e97870f8a7f53). [NOTICE](https://huggingface.co/handy-computer/parakeet-tdt-0.6b-v3-gguf/blob/d8d8c32cb2017c57e5307767343e97870f8a7f53/NOTICE) and [LFS pointer](https://huggingface.co/handy-computer/parakeet-tdt-0.6b-v3-gguf/raw/d8d8c32cb2017c57e5307767343e97870f8a7f53/parakeet-tdt-0.6b-v3-Q8_0.gguf).

- parakeet-tdt-0.6b-v3-Q8_0.gguf · 739,508,576 bytes
- SHA-256 5859f77944efcd8eafa23a6350731960b2b55b2203df51f319665c807d802cc7

**Streaming Sortformer 4spk v2.1, optional.** [NVIDIA](https://huggingface.co/nvidia/diar_streaming_sortformer_4spk-v2.1) → [GGUF by handy-computer](https://huggingface.co/handy-computer/diar_streaming_sortformer_4spk-v2.1-gguf/tree/60ebab3ef7cae9869be0abcde13360347e96ba03). Its license is the NVIDIA Open Model License, not CC BY 4.0. The full text and NOTICE are in licenses/sources and Notices.txt. Recap does not distribute the weights. The user downloads them after confirming.

- diar_streaming_sortformer_4spk-v2.1-Q8_0.gguf · 139,310,336 bytes
- SHA-256 a5dacdc650790266c7a362e54e6bf51952015487edaa606c4e11632bc32442a9

The GGUF publisher repackaged the tensors and reduced precision to Q8_0. Recap does not change the weights. For both speech recognition files, Git LFS, API metadata and HTTPS headers matched. V3 was downloaded in full and verified. For Ultra, an existing local copy was verified. CDN availability and the [Hugging Face terms of service](https://huggingface.co/terms-of-service) may change. SHA-256 confirms that the bytes match the approved snapshot. It does not by itself establish rights to the training data.

## Check before publishing

1. **Owner's decision.** MIT has been chosen for Recap's own code. Rights to the name and marks remain to be confirmed.
2. **Audit limits.** Some embedded llama.cpp, YaRN, Arm and SLEEF fragments do not state the exact revision they were originally taken from. The headers in the pinned package were checked and additional notices were included. If a fully documented chain is required, obtain confirmation of the versions from upstream. Rights to training data, patents, trademarks and local call recording laws were not reviewed separately.
3. **Apple.** Icon.swift generates the app icon. SF Symbols are requested through the system API. Font files, symbol files, say voices and synthetic audio are not distributed. SDKs and system frameworks are not copied. Before an external release, check the [Apple terms](https://developer.apple.com/support/terms/) and [SF Symbols](https://developer.apple.com/design/human-interface-guidelines/sf-symbols) guidance. The local self-signed certificate is intended for local use. For normal external distribution, prepare a Developer ID signature and notarization.
4. **Release control.** Keep Notices.txt and licenses/ when packaging. When dependencies change, recheck their terms, embedded sources and the link map. Test permissions and recording with different audio devices on a separate Mac. No live conversations were recorded during the audit.

## Repeating the review

On macOS arm64 with Python 3.11+, run these commands in the unpacked source directory. For an audit with an empty cache, fetch all dependencies in the lock file, including inactive ones.

    cargo fetch --locked
    ./signing.sh setup
    ./build.sh
    python3 audit.py
    cargo tree --locked --target aarch64-apple-darwin -e normal,build
    otool -L build/Recap.app/Contents/MacOS/{Recap,recap-core}
    codesign --verify --deep --strict --verbose=2 build/Recap.app

audit.py regenerates Notices.txt and the inventories from reviewed local texts, Cargo and target/recap-worker.map. It is set up for the current graph. The Rust snapshots and external sources in licenses/sources/ are checked by hand. After changing these materials, build again so that they are included in the signed bundle.
