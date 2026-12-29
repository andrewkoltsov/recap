# Recap 0.5.1 • аудит сторонних лицензий

29 декабря 2026 года · macOS arm64 · сборка 501 · Rust 1.86.0

**Вывод.** Для проверенной конфигурации не найдено требования открыть весь собственный код Recap под лицензией одной из зависимостей. В приложение и исходники включены тексты лицензий и атрибуция. Веса распространяются их издателями отдельно. Начиная с 0.4.0 собственный код Recap распространяется по лицензии MIT, см. LICENSE. Это техническая проверка конкретной версии, юридической гарантии она не даёт.

## Изменения в 0.5.1

Состав и версии сторонних зависимостей не менялись. Изменены только локальное подавление эха, тесты и сборка. Новый юридический аудит не проводился.

## Изменения в 0.5.0

В этой локальной сборке состав сторонних зависимостей и источники моделей не менялись. Перечень пакетов и уведомления проверены скриптом audit.py. Полный юридический аудит заново не проводился. В реализации запуска пользовательской команды из 0.4.0 есть зависимость от недокументированных системных функций macOS в ShellTask.swift. Перед внешним выпуском её нужно оценить отдельно.

## Изменения в 0.4.0

Собственный код получил лицензию MIT. Новые функции используют штатные API macOS, включая CoreAudio. Добавлена необязательная загрузка модели Sortformer под NVIDIA Open Model License. Сторонние компоненты в сборке и их версии прежние. Полный аудит заново не проводился.

## Изменения в 0.3.5

Изменён только выбор ширины значка записи. Cargo.lock, сторонние компоненты и условия лицензий прежние. Полный аудит заново не проводился.

## Изменения в 0.3.4

Значок со всеми состояниями рисует собственный код, добавлена проверка его видимости. Использованы штатные API macOS. Cargo.lock, сторонние компоненты и условия лицензий прежние. Полный аудит заново не проводился.

## Изменения в 0.3.3

Адаптивная ширина значка записи сделана собственным кодом и штатными API AppKit. Cargo.lock, сторонние компоненты и условия лицензий прежние. Полный аудит заново не проводился.

## Изменения в 0.3.2

Изменены только подпись сборки, номер версии и документация. Cargo.lock, сторонние компоненты и условия лицензий прежние. Полный аудит заново не проводился.

## Изменения в 0.3.1

Для восстановления видимости и повторного открытия меню используются штатные API AppKit. Сторонние библиотеки и ресурсы не добавлены. В версии 0.3.1 повторно проверены контрольные суммы пакетов, целевое дерево, карта компоновки и уведомления. Набор сторонних компонентов и условия лицензий не менялись.

## Изменения в 0.3

Волна записи, точка и предупреждение отрисовываются собственным кодом в Indicator.swift. Пульсация использует системную Core Animation (QuartzCore). Preview.swift рисует пример того же индикатора. Файлы шрифтов и внешние графические ресурсы не добавлены. Исправление обработки остановки использует существующий ScreenCaptureKit.

Версия recap-core стала 0.3.0. Сверены Cargo.lock, целевое дерево, контрольные суммы пакетов и карта компоновки. В карте 243 входных объекта из rlib. Состав и версии сторонних зависимостей, источники GGUF и исходные тексты лицензий остались прежними. Обновлены версия в Notices.txt и корень дерева Cargo. Оригинальные уведомления поставляются без перевода.

## Что входит в поставку

| Слой | Состав и результат |
|---|---|
| Архив исходников | Swift, Rust, Cargo.lock, скрипты, собственный значок Recap.icns и его генератор Icon.swift, уведомления и отчёт. Исходники пакетов Cargo, SDK и модели не вложены. |
| Recap.app | Исполняемые файлы Recap и recap-core. Статические части Rust, transcribe.cpp и ggml, включая CPU и встроенные шейдеры Metal. Системные библиотеки предоставляются macOS. В Contents/Resources лежат Notices.txt и licenses/. |
| Загрузка пользователем | Две модели распознавания и необязательная модель разделения голосов в формате GGUF Q8_0. Recap обращается к закреплённым ревизиям Hugging Face и сверяет размер и SHA-256. В дистрибутиве только короткие текстовые указатели Git LFS, LICENSE и NOTICE. |
| Исключено в 0.1 | transcribe-rs, ort, ort-sys и статическая ONNX Runtime. Они отсутствуют в текущем Cargo.lock, дереве и карте линковки. Обе целевые модели работают через transcribe.cpp. Старый резервный формат ONNX больше не поддерживается. |

## Rust и границы проверки

Сверены контрольные суммы всех 21 архивов .crate с Cargo.lock, SPDX из манифестов, вложенные LICENSE, COPYING и UNLICENSE. В целевом дереве 19 внешних пакетов. Пять обычных зависимостей, 14 зависимостей сборки и процедурных макросов. Ещё два пакета есть только в lock-файле. Сам recap-core не включён в эти числа. Классификация «обычная» отражает граф Cargo. Отдельная объектная секция у каждого пакета после оптимизации не обязательна.

Проверяемый перечень с URL, версиями, SHA-256 и именами файлов лицензий находится в licenses/cargo.csv. Граф сохранён в licenses/cargo-tree.txt. Список входных объектов из карты линковки без путей пользователя находится в licenses/worker-objects.txt. Файлы есть и в приложении, и в исходниках. [Методика cargo tree](https://doc.rust-lang.org/cargo/commands/cargo-tree.html).

| Пакет и первоисточник | Версия | Роль | SPDX |
|---|---|---|---|
| [cc](https://crates.io/crates/cc/1.16.0) | 1.16.0 | сборка / макрос | MIT OR Apache-2.0 |
| [cmake](https://crates.io/crates/cmake/0.1.58) | 0.1.58 | сборка / макрос | MIT OR Apache-2.0 |
| [find-msvc-tools](https://crates.io/crates/find-msvc-tools/0.1.18) | 0.1.18 | сборка / макрос | MIT OR Apache-2.0 |
| [itoa](https://crates.io/crates/itoa/1.0.19) | 1.0.19 | сборка / макрос | MIT OR Apache-2.0 |
| [log](https://crates.io/crates/log/0.4.35) | 0.4.35 | обычная | MIT OR Apache-2.0 |
| [memchr](https://crates.io/crates/memchr/2.8.4) | 2.8.4 | сборка / макрос | Unlicense OR MIT |
| [proc-macro2](https://crates.io/crates/proc-macro2/1.0.112) | 1.0.112 | сборка / макрос | MIT OR Apache-2.0 |
| [quote](https://crates.io/crates/quote/1.0.47) | 1.0.47 | сборка / макрос | MIT OR Apache-2.0 |
| [serde](https://crates.io/crates/serde/1.0.230) | 1.0.230 | только lock | MIT OR Apache-2.0 |
| [serde_core](https://crates.io/crates/serde_core/1.0.230) | 1.0.230 | сборка / макрос | MIT OR Apache-2.0 |
| [serde_derive](https://crates.io/crates/serde_derive/1.0.230) | 1.0.230 | только lock | MIT OR Apache-2.0 |
| [serde_json](https://crates.io/crates/serde_json/1.0.157) | 1.0.157 | сборка / макрос | MIT OR Apache-2.0 |
| [shlex](https://crates.io/crates/shlex/2.0.1) | 2.0.1 | сборка / макрос | MIT OR Apache-2.0 |
| [syn](https://crates.io/crates/syn/3.0.10) | 3.0.10 | сборка / макрос | MIT OR Apache-2.0 |
| [thiserror](https://crates.io/crates/thiserror/2.0.24) | 2.0.24 | обычная | MIT OR Apache-2.0 |
| [thiserror-impl](https://crates.io/crates/thiserror-impl/2.0.24) | 2.0.24 | сборка / макрос | MIT OR Apache-2.0 |
| [transcribe-cpp](https://crates.io/crates/transcribe-cpp/0.6.0) | 0.6.0 | обычная | MIT |
| [transcribe-cpp-sys](https://crates.io/crates/transcribe-cpp-sys/0.6.0) | 0.6.0 | обычная | MIT |
| [transcribe-cpp-types](https://crates.io/crates/transcribe-cpp-types/0.6.0) | 0.6.0 | обычная | MIT |
| [unicode-ident](https://crates.io/crates/unicode-ident/1.0.27) | 1.0.27 | сборка / макрос | (MIT OR Apache-2.0) AND Unicode-3.0 |
| [zmij](https://crates.io/crates/zmij/1.0.23) | 1.0.23 | сборка / макрос | MIT |

Для альтернатив с OR можно использовать ветку MIT. Формулировка AND в unicode-ident дополнительно требует учитывать Unicode-3.0. В Notices.txt сохранены обе предлагаемые лицензии, где они поставлялись вместе. Для [MIT](https://opensource.org/license/mit) сохраняйте уведомления об авторских правах и условия разрешения. Для [Unicode](https://www.unicode.org/license.txt) сохраняйте copyright и permission notice. При применении [Apache 2.0](https://www.apache.org/licenses/LICENSE-2.0) передавайте текст лицензии, сохраняйте применимые уведомления и NOTICE, отмечайте изменённые файлы при их распространении. Наличие текста лицензии в приложении не меняет лицензию собственного кода.

**Стандартная библиотека Rust.** Карта компоновки также показывает std, alloc, core, panic_unwind, addr2line, gimli, object, rustc_demangle и compiler_builtins. Сохранены штатный COPYRIGHT-library.html Rust 1.86 под именем licenses/Rust-library.html, MIT, BSD-2-Clause, Unicode, Apache 2.0 и LLVM exception. В частности для compiler_builtins 0.1.146 важны совмещённые условия MIT и Apache с исключением LLVM. Полный документ Rust охватывает и другие платформы. Упомянутые в нём fortanix-sgx-abi с MPL и r-efi с альтернативой LGPL не обнаружены в карте macOS. При смене toolchain обновить этот снимок. [Rust](https://github.com/rust-lang/rust/blob/1.86.0/COPYRIGHT), [compiler_builtins](https://crates.io/crates/compiler_builtins/0.1.146), [исключение LLVM](https://llvm.org/LICENSE.txt).

## Нативный код

Проверены снимок transcribe-cpp-sys 0.6.0 из Cargo, его .cargo_vcs_info.json, CMakeCache, transcribe-link.json, заголовки исходников и карта линковки. В сборке присутствуют libtranscribe.a, libggml.a, libggml-base.a, libggml-cpu.a, libggml-metal.a. Нативные объекты упакованы в Rust rlib. Системный Accelerate включён. OpenMP, отдельный BLAS и динамические плагины выключены. Один otool -L не выявил бы статические компоненты.

| Компонент | Версия или происхождение | Обработка |
|---|---|---|
| [transcribe.cpp](https://github.com/handy-computer/transcribe.cpp/blob/fcdf11ce393741db1bf7a84c9d3b6d74c6684866/LICENSE) | 0.6.0, fcdf11ce393741db1bf7a84c9d3b6d74c6684866 | MIT. Текст лицензии и [уведомления проекта](https://github.com/handy-computer/transcribe.cpp/blob/v0.6.0/THIRD-PARTY-LICENSES.md) включены. |
| [ggml](https://github.com/handy-computer/transcribe.cpp/blob/v0.6.0/ggml/UPSTREAM) | 2ca32666e16586ff4e8008b8c92f2e534b8e4f51 с шестью патчами издателя | [MIT](https://github.com/handy-computer/transcribe.cpp/blob/v0.6.0/ggml/LICENSE). Pin сохранён в licenses/sources/ggml-pin. |
| [miniz](https://github.com/richgel999/miniz/blob/3.1.1/LICENSE) | 3.1.1, d10b03cc73475af673df40f06e5cefd1d5f940d9 | Включён MIT с уведомлениями RAD, Valve, Rich Geldreich и Tenacious. На историческую пометку public domain не полагались. |
| [Silero VAD](https://github.com/handy-computer/transcribe.cpp/blob/v0.6.0/src/third_party/silero_vad/UPSTREAM) | 6.2.3, порт сегментации | MIT. Текст сохранён. Весов Silero нет. |
| [llamafile SGEMM](https://github.com/handy-computer/transcribe.cpp/blob/v0.6.0/ggml/src/ggml-cpu/llamafile/sgemm.cpp) | встроенная версия, Mozilla Foundation 2024 | Включено разрешение MIT из заголовка файла. |
| [YaRN](https://github.com/jquesnelle/yarn/blob/master/LICENSE) | адаптация для CPU и Metal, Quesnelle и Peng | MIT. Текст и авторство включены. |
| [llama.cpp](https://github.com/ggml-org/llama.cpp/blob/master/LICENSE) и Unicode | алгоритмы токенизации и срезы таблиц, отмечены в [transcribe-unicode.h](https://github.com/handy-computer/transcribe.cpp/blob/v0.6.0/src/transcribe-unicode.h) | MIT и Unicode-3.0, включены оба уведомления. |
| [SLEEF](https://github.com/handy-computer/transcribe.cpp/blob/v0.6.0/src/arch/nemotron3_diar/torch_logf.h) | адаптация для Nemotron, Naoki Shibata и соавторы | Включены атрибуция и [Boost 1.0](https://www.boost.org/LICENSE_1_0.txt). |
| [Arm optimized routines](https://github.com/ARM-software/optimized-routines/blob/v23.01/math/v_expf.c) | происхождение отмечено в [vec.h](https://github.com/handy-computer/transcribe.cpp/blob/v0.6.0/ggml/src/ggml-cpu/vec.h) | Выбрана ветка MIT, включены [текст и атрибуция](https://github.com/ARM-software/optimized-routines/blob/master/LICENSE). |

Перечислены и компоненты, функции которых Recap напрямую не вызывает. Файл конвертера Phonon из upstream не входит в нативную сборку. Заимствование OpenVINO в vec.h ограждено условием ARM SVE, в текущей конфигурации Apple Silicon эта ветка не используется. При сборке для других архитектур, подключении новых бэкендов или публикации полного vendored-дерева аудит нужно повторить.

## Веса и атрибуция

Издатели обеих моделей распознавания указывают [Creative Commons Attribution 4.0](https://creativecommons.org/licenses/by/4.0/legalcode.en). Обе версии содержат отдельные NOTICE об изменениях. Пользователю доступны оригинальные тексты в разделе «Модели» → «Авторы и лицензии». При передаче копий сохраняйте атрибуцию, ссылку на лицензию, исходники происхождения, уведомления об изменениях и отказах от гарантий. Обозначайте новые изменения, не приписывайте издателям поддержку продукта и не ограничивайте предоставленные лицензией права. Это условия для моделей. Собственный код Recap ими автоматически не лицензируется.

**Parakeet Ultra.** [NVIDIA Parakeet TDT 0.6B v3](https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3) → [дообучение Moondream, 73175eb](https://huggingface.co/moondream/parakeet-ultra) → [GGUF от handy-computer](https://huggingface.co/handy-computer/parakeet-ultra-gguf/tree/a1539be1b849ea7463b88343e5277b373d0c4ea9). [NOTICE](https://huggingface.co/handy-computer/parakeet-ultra-gguf/blob/a1539be1b849ea7463b88343e5277b373d0c4ea9/NOTICE) и [указатель LFS](https://huggingface.co/handy-computer/parakeet-ultra-gguf/raw/a1539be1b849ea7463b88343e5277b373d0c4ea9/parakeet-ultra-Q8_0.gguf).

- parakeet-ultra-Q8_0.gguf · 740 363 168 байт
- SHA-256 007a59761e9258779f189df396b50d12b83bb5b79e66df4b955c230d2f2a0a59

**Parakeet TDT 0.6B v3.** [NVIDIA, 6d590f7 по NOTICE](https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3) → [GGUF от handy-computer](https://huggingface.co/handy-computer/parakeet-tdt-0.6b-v3-gguf/tree/d8d8c32cb2017c57e5307767343e97870f8a7f53). [NOTICE](https://huggingface.co/handy-computer/parakeet-tdt-0.6b-v3-gguf/blob/d8d8c32cb2017c57e5307767343e97870f8a7f53/NOTICE) и [указатель LFS](https://huggingface.co/handy-computer/parakeet-tdt-0.6b-v3-gguf/raw/d8d8c32cb2017c57e5307767343e97870f8a7f53/parakeet-tdt-0.6b-v3-Q8_0.gguf).

- parakeet-tdt-0.6b-v3-Q8_0.gguf · 739 508 576 байт
- SHA-256 5859f77944efcd8eafa23a6350731960b2b55b2203df51f319665c807d802cc7

**Streaming Sortformer 4spk v2.1, необязательная.** [NVIDIA](https://huggingface.co/nvidia/diar_streaming_sortformer_4spk-v2.1) → [GGUF от handy-computer](https://huggingface.co/handy-computer/diar_streaming_sortformer_4spk-v2.1-gguf/tree/60ebab3ef7cae9869be0abcde13360347e96ba03). Лицензия NVIDIA Open Model License, а не CC BY 4.0. Полный текст и NOTICE лежат в licenses/sources и Notices.txt. Recap не распространяет веса, их скачивает пользователь после подтверждения.

- diar_streaming_sortformer_4spk-v2.1-Q8_0.gguf · 139 310 336 байт
- SHA-256 a5dacdc650790266c7a362e54e6bf51952015487edaa606c4e11632bc32442a9

Издатель GGUF переупаковал тензоры и уменьшил точность до Q8_0. Recap не меняет веса. Для обоих файлов совпали Git LFS, метаданные API и заголовки HTTPS. Полностью скачана и проверена v3. Для Ultra проверена существующая локальная копия. Доступность CDN и [условия сервиса Hugging Face](https://huggingface.co/terms-of-service) могут меняться. SHA-256 проверяет соответствие байтов утверждённому снимку и сам по себе не подтверждает права на обучение.

## Что проверить перед публикацией

1. **Решение владельца.** Для собственного кода выбрана MIT. Остаётся подтвердить права на название и обозначения.
2. **Ограничения аудита.** У встроенных фрагментов llama.cpp, YaRN, Arm и SLEEF в части исходников нет точных ревизий первичного заимствования. Проверены заголовки закреплённого пакета, включены дополнительные уведомления. При требовании документально полной цепочки получить подтверждение версий у upstream. Права на обучающие данные, патенты, товарные знаки и местное законодательство о записи звонков отдельно не проверялись.
3. **Apple.** Значок приложения сгенерирован Icon.swift. SF Symbols запрашиваются через системный API. Файлы шрифтов, символов, голоса say и синтетическое аудио не поставляются. SDK и системные фреймворки не копируются. Перед внешним выпуском сверить [условия Apple](https://developer.apple.com/support/terms/) и [SF Symbols](https://developer.apple.com/design/human-interface-guidelines/sf-symbols). Подпись локальным самоподписанным сертификатом предназначена для локального запуска. Для обычной внешней поставки подготовить Developer ID и нотариализацию.
4. **Контроль релиза.** Сохранить Notices.txt и licenses/ при упаковке. На изменившихся зависимостях заново проверить условия, встроенные исходники и карту линковки. На отдельном Mac проверить разрешения и запись с разными аудиоустройствами. Никаких живых разговоров при аудите не записывали.

## Повторение проверки

На macOS arm64 запустите в распакованном каталоге исходников с Python 3.11+. Для аудита с пустым кэшем загрузите все зависимости из lock-файла, включая неактивные.

    cargo fetch --locked
    ./signing.sh setup
    ./build.sh
    python3 audit.py
    cargo tree --locked --target aarch64-apple-darwin -e normal,build
    otool -L build/Recap.app/Contents/MacOS/{Recap,recap-core}
    codesign --verify --deep --strict --verbose=2 build/Recap.app

Скрипт audit.py регенерирует Notices.txt и перечни на основе проверенных локальных текстов, Cargo и target/recap-worker.map. Он настроен на текущий граф. Снимки Rust и внешние источники в licenses/sources/ проверяются вручную. После изменения материалов повторите сборку, чтобы они вошли в подписанный пакет.
