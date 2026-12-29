# Changelog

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

## Earlier versions (in Russian)

### Исправление в 0.3.5

Значок записи больше не мигает рядом с выемкой. Системный индикатор захвата встаёт слева от Recap, если помещаются оба, иначе справа, и тогда места для Recap становится меньше. В 0.3.4 из-за этого таймер появлялся и пропадал каждую секунду. Теперь Recap заранее оставляет место под индикатор и не возвращает таймер, пока места не станет заметно больше. Тест меню проверяет это на модели строки меню.

### Изменения в 0.3.4

Волна видна всегда, состояние показывает кружок поверх неё. Красный — запись, зелёный — расшифровка готова, оранжевый — ошибка, серый — запуск или завершение записи. Таймер показывается, только если помещается. Без него значок записи занимает столько же места, сколько обычная волна. Recap проверяет, показала ли macOS значок на самом деле, и убирает таймер, если система скрыла значок рядом с выемкой. В пункте меню «Остановить запись» снова виден белый квадрат в красном круге.

### Изменение в 0.3.3

Во время записи macOS добавляет в строку меню свой индикатор. На Mac с выемкой он сдвигал широкий значок Recap, и система скрывала его целиком. Теперь Recap измеряет место от правого края значка до выемки и выбирает самый полный вид, который помещается: волна, точка и таймер, затем точка и таймер, затем одна точка. Вид меняется, только когда позиция устоялась. Предупреждение об отсутствии звука видно во всех вариантах. Если справа слишком много других значков, macOS может скрыть и одну точку. Тогда передвиньте Recap правее, удерживая ⌘.

### Изменение в 0.3.2

До 0.3.1 включительно подпись ad hoc менялась с каждой сборкой. macOS считала новую сборку другим приложением и снова просила доступ, хотя переключатель в настройках был включён. Теперь все сборки подписаны одним локальным сертификатом. При переходе на 0.3.2 доступ нужно выдать ещё раз. Завершите старую версию, удалите Recap кнопкой «−» в разделе «Запись экрана и системного звука», затем откройте 0.3.2, начните запись и разрешите доступ. Функции приложения не менялись.

### Исправление в 0.3.1

При проверке версии 0.3 macOS запомнила скрытое состояние тестового значка для обычного запуска. В 0.3.1 рабочий и тестовый значки используют разные имена для сохранения состояния. При обычном запуске Recap явно включает показ значка. В версии 0.3.1 повторно проверены тестовое меню, обработка остановки и восстановление видимости при обычном запуске на Mac с выемкой экрана.

### Проверено в 0.3

В изолированном тесте AppKit проверены первый пункт меню, его действие, подписи для VoiceOver и подсказки, смена языка, размеры кнопки, режим без анимации, предупреждение при отсутствии аудио и исчезновение точки после остановки. Тест использует скрытую кнопку и проверяет комбинацию в меню без регистрации глобальных клавиш. Preview.swift рисует две темы нативным кодом индикатора.

StopTests.swift имитирует обычную и внешнюю остановку, повторные уведомления и ошибки. Только userStopped в домене ScreenCaptureKit считается штатной внешней остановкой. Тест проверяет закрытие WAV и число вызовов stopCapture. Тест AppKit отдельно проверяет очередь и индикацию ошибки. test.sh передаёт синтетическое аудио через преобразователь и имитирует внешнюю остановку перед распознаванием. Захват реального звука и действия через системный индикатор macOS в этих тестах не выполняются.

Тест меню использует временный профиль, переключает системный, английский и русский режимы, повторно читает выбор с диска и проверяет даты истории, ошибки, меню моделей, подсказки записи и инструкции Codex. Для имитации состояния записи создаются пустые дорожки без запуска захвата. test.sh отдельно проверяет заголовки, обе метки источников, совпадение текста смешанной речи и сообщения Rust на двух языках. Для теста на обеих моделях запустите обе команды test.sh из раздела выше. В приложении выбор языка оформления передаётся дочернему процессу через RECAP_LANGUAGE и не передаётся в распознавание.

В версии 0.3 повторно проверены отказы при ошибках размера и SHA-256, очередь восстановления, переключение моделей и синтетическая речь на ранее полученных проверенных GGUF. Большие файлы заново не скачивались.

### Загрузки и распознавание в 0.1

В отдельном профиле успешно прошли импорт Ultra, полная HTTPS-загрузка v3 с проверкой SHA-256, отмена передачи, отказы при неверном размере и хеше, повторное открытие и переключение. Для Ultra сверены адрес, заголовки сервера и локальный файл, повторной полной загрузки не было. Обе модели офлайн распознали RU, EN, PL и смешанную фразу. Ultra выдала «Давай проверим pull request и запустим integration tests перед релизом». V3 написала «Integration Tests» с заглавных букв.

Проверены меню, регистрация ⇧⌥⌘R, синтетические буферы, обработка 41-секундного примера по частям и формирование URL черновика. Реальная запись, разрешения macOS, маршрутизация в наушники и открытие чата не тестировались.
