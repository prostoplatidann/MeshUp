# Frog Guide: исправление запуска локального движка и переход на Gemma 3 1B

**База патча:** опубликованная `v1.11.1-beta.7` / `dev-unstable`, `f73dc1fff46b9a7f4528fc48c1f7f29e180c2ed6`. Не релиз, не готовый подписанный APK, удалённая ветка не изменялась. Здесь исправление технического запуска локальной модели и подготовленный один новый кандидат Gemma 3 1B Instruct. Не внедряем исследовательские русские адаптеры R1/R2: их независимый вердикт NO-GO. Нет платных API, облачного ИИ, новых пользовательских разрешений, доступа к ПК или данных реальных школьников.

## Почему beta.7 отвечала «Движок не ответил в отведённое время»

Нашлась не только задержка генерации. В опубликованной `android_overlay/FrogModels.kt` на **каждый** вопрос сначала проверялся SHA-256 всего файла, затем isolated service заново получал PFD, а `frog_engine.cpp` называл его строкой `/proc/self/fd/N` для llama.cpp. В закреплённой версии llama исходники `gguf_init_from_file` и `llama_file` реально заново вызывают `ggml_fopen`, то есть повторно открывают pathname. Изолированный процесс может иметь уже переданный FD на закрытый приватный inode, но не права повторно открыть его по пути; передача дескриптора сама по себе не передаёт новое право на open по имени. Единый `finish(null)` скрывал отказ формирования runtime, RAM, ABI, хэша, сервис/разрешения/open и настоящий timeout под одной надписью.

**Причинный эксперимент, а не утверждение о конкретном телефоне:** Linux UID1000 без эффективных capability, открытый read-only точный Qwen3 .6B Q8_0 (639 446 688 B, SHA256 `9465e63a22add5354d9bb4b99e90117043c7124007664907259bd16d043bb031`), путь chmod000. Повторный open `/proc/self/fd/N` дал **EACCES errno13** даже при существующем исходном FD. Исправленная закреплённая llama.cpp загрузила этот же открытый descriptor через dup/fdopen+mmap и сгенерировала 8 greedy токенов, **побайтно совпавших** с обычной загрузкой. 8/8 FD/DAC и 4/4 применения/целостности source-патча прошли; split GGUF, чужие writable/invalid/pipe/directory/O_PATH дескрипторы отклонены. Доказательства в `FD-LOADER.md`/evidence. Android SELinux/Binder и именно телефон пользователя ещё не испытаны, поэтому это подтверждённая причина возможного отказа доступа, а не доказанный диагноз конкретного устройства.

## Что заимствовано у PocketPal, а что нет

Изучен [PocketPal AI, MIT, ae0e943826e4fb50248a78fab2707c66bf660ac5](https://github.com/a-ghorbani/pocketpal-ai/tree/ae0e943826e4fb50248a78fab2707c66bf660ac5). Первичные места: [ModelStore.ts](https://github.com/a-ghorbani/pocketpal-ai/blob/ae0e943826e4fb50248a78fab2707c66bf660ac5/src/store/ModelStore.ts#L2530-L2625) — загрузка через initLlama, progress, удержание локального контекста; [освобождение контекста](https://github.com/a-ghorbani/pocketpal-ai/blob/ae0e943826e4fb50248a78fab2707c66bf660ac5/src/store/ModelStore.ts#L2689-L2780) — abortActive generation lease перед release; [memorySettings.ts](https://github.com/a-ghorbani/pocketpal-ai/blob/ae0e943826e4fb50248a78fab2707c66bf660ac5/src/utils/memorySettings.ts) — явная политика mmap и квантований. [MIT license](https://github.com/a-ghorbani/pocketpal-ai/blob/ae0e943826e4fb50248a78fab2707c66bf660ac5/LICENSE). Мы не копировали приложение/сторонние бинарники, а используем понятные архитектурные принципы: разделять load и generation, иметь lease, единственного worker, явную отмену/освобождение, прогресс и лимиты. В дневнике требования к приватности строже: никакого сохранённого KV истории; **только веса** остаются в isolate, а каждый запрос получает свежий context. Не импортируем remote engines/server/chat history PocketPal.

## Карта исправления

- `tool/prepare_frog_engine.py` + `tool/frog_verified_fd.patch`: только закреплённый upstream `0c1f39a9ae68d502bc73b2901e6985ae9f4557a1`, исходный SHA, SHA патча и точные hashes до/после; fuzz=0, mismatch fail closed. Включение только compile definition `MESHUP_VERIFIED_MODEL_FD` на actual ggml-base и llama targets. Внутренний marker `meshup-verified-fd:<fd>` получает строго decimal FD в read-only regular single-file mode. dup/F_DUPFD_CLOEXEC, fstat, fdopen; нет повторного open приватного pathname, direct I/O/split для marker запрещены. Не произвольный path из Dart.
- `android_overlay/FrogModels.kt`: `Os.open` фиксированного приватного имени с NOFOLLOW/NONBLOCK, `fstat/lstat`, `Os.pread` хэширует **тот же FD** без изменения позиции, сравнение inode/dev/size/mode/uid/links/mtime/ctime до и после SHA, затем именно этот FD передаётся Binder (не re-open пути). API27+ точные наносекундные timestamps, API24–26 полная проверка/новая загрузка для каждого запроса, no warm reuse. Session lease только для текущего owner, модели, проверенного файла и foreground. Одиночный worker, повторная проверка identity на отправке/результате, idle 60s, cancel on loss of owner/PIN/app foreground/memory and model switch/remove. В случае зависшего native worker отмена и отдельный isolated process watchdog, не убийство главного процесса. Descriptor-backed model может удерживать inode до освобождения mmap после удаления: не обещаем мгновенное сокращение диска/RAM.
- `FrogRuntimePolicy.kt` чистый реально используемый policy: RAM cold/warm, same-file, API gate, live request/owner, фазовые абсолютные deadlines; поздний progress назад **не продлевает** deadline. Отдельный JVM regression, 19 групп. После проверенного cold model при повторе достаточно ограниченного headroom для свежего context, не нужно снова требовать весь объём cold reserve. Если lowMemory/переход в фон, session сбрасывается.
- `frog_engine.cpp`: weights-only cache, same fstat+key, новый 512-token context для каждого сообщения, один–два CPU threads, bounded grammar, BOS/EOG check Gemma, 96 max new tokens. Системный шаблон укорочен. JSON завершается по настоящей закрывающей скобке вне строки, не по первому `}` внутри текста; отбрасываем незаконченный/повреждённый ответ. Native abort callback, `status` и `release`, фазовые таймауты и counters. При mmap fail в маленьком профиле допустим descriptor reads fallback в **том же** load deadline; никаких обходов верификации. Runtime/progress payload не содержит names/grades/tokens/paths/prompts. Context освобождается при выходе, history/KV не сохраняется.
- `MainActivity.kt`: на Pause, focus loss и low-memory отмена/развязка; на Destroy close executors. Изоляция service `exported=false`, `isolatedProcess=true`, trusted Messenger sendingUid, distinct UID runtime guard (API28+ isIsolated, на API24–27 distinct UID/private binding). Existing manifest permissions не расширены.
- `models.dart` / `brain.dart` / `conversation.dart`: типизированный status result, verified progress poll, кнопка «Отмена», gate на текущий route/owner/lifecycle, поздние события отбрасываются; локальная базовая реакция явно отделена от экспериментальной генерации. Виджет показывает конкретный `file_missing / file_invalid / file_changed / low_memory / unsupported / load_failed / template_invalid / phase timeout / service_lost / invalid_output` вместо одинакового null timeout. Основной Flutter transport watchdog лишь аварийный запас 180s, native deadlines строже. JSON whitelist + nonEcho, источник фактов остаётся локальным. Явные sensitive запросы отсеиваются до native/memory; это ограниченный эвристический guard, не абсолютная гарантия или модератор.
- `verify_frog_apk_payload.py` требует точные embedded model manifest, Gemma terms/policy/license SHA и Notice, ARM64 marker реального patched loader (не просто слово в JNI), пять JNI entrypoint, ARM32 безопасную stub, запрет встроенных GGUF/safetensors/книжной коллекции. CI подписывает как раньше только при авторизованном теге, здесь тега нет.

### Бюджеты именно фаз, не один таймер

| Этап для рекомендуемой Gemma | Main-process лимит | Что показываем |
|---|---:|---|
| Verify (cold) |35с|проверка SHA в процентах, несовпадение отдельным кодом|
| Bind isolated service |8с|запуск движка; отказ/потеря IPC отдельно|
| Load |30с / native28с|progress llama load, buffered fallback в том же бюджете|
| Fresh context |12с / native10с|подготовка контекста|
| Prefill |25с / native23с|обработка сообщения по батчам|
| Generation |45с / native43с|число токенов, incomplete отдельно; cancel|

Абсолютный лимит каждой стадии не сбрасывается повторным progress; если код завис внутри native вызова, main watchdog отзывает request и освобождает isolate. При уже подготовленных весах не повторяем многосотметровый SHA/load; свежий context недорогой, данных прежних сообщений в нём нет. Суммарный Dart safety ceiling нужен только если native channel вообще перестал возвращать события; не считаем любое ожидание тайм-аутом. Пользователь видит причину, а не самодельное «прошло 75 секунд» для каждого сбоя.

### Измерения на старой .6B для диагностики runtime (не новый эксперимент модели)

Exact official Q8_0, один synthetic greeting, CPU x86_64, не устройство. Старый host runtime beta.7 при 4 threads — **8.91с** cold. Исправленный runtime с тем же Qwen до замены, один и тот же FD:

| Threads | Cold + warm (2 валидных JSON) | Cold load | Warm load | Warm prefill + generation |
|---|---:|---:|---:|---:|
|1|6.90с|396ms|0ms|2015+905ms|
|2|7.13с|574ms|0ms|1796+1139ms|
|4|18.47с|378ms|0ms|1513+3652ms|

Это наблюдённое время на конкретной облачной нагрузке; не гарантирует оптимум смартфона. Поэтому консервативный cap 2 threads вместо прежних 4; не запускаем «больше потоков = быстрее». Reuse с A→B→A: 3/3 валидно, первый и третий текст совпали, отдельный context. Cold cancel → CANCELLED code, следующий cold retry успешно. Фактический новый полный engine на inherited read-only FD с chmod000 path 2/2 валидных JSON; writable FD отвергнут invalid_request. Все 8 случаев/сырой output в `evidence/qwen-before-gemma-runtime-regression.json`. Старые Qwen результаты — **доказательство исправления механизма** прежнего дефекта, не рекомендация Qwen и не новое дообучение. Модельный ответ всё ещё может ошибаться.

## Gemma 3 1B Instruct — единственный новый локальный кандидат

По указанию владельца активный каталог `schema:2`, единственный `id=gemma1b`. Exact public Ollama distribution `gemma3:1b-it-q4_K_M`, 806 058 400 B (~769 MiB), SHA256 `2f8c3d137f2496dcb4019e17a50f2974b89c1be1a742db3c80cc86f91cafeeef`, неизменяемый URL blob digest и отдельно проверенный registry manifest SHA `97558784bdc9175075a72655bf360b15da17df6b3b9e5182af9f8c0c8e58ba7c`; лицензия **Gemma Terms of Use**, не MIT/Apache. Официальный Google QAT HF gated (`google/gemma-3-1b-it-qat-q4_0-gguf`) **не обходим**. Точные ссылки, metadata, manifest, официальный шаблон и границы в `GEMMA-SOURCES.md`. Источник с отдельным лицензионным слоем; актуальные Terms/Prohibited Use и Notice embedded, hashes в подписанном APK manifest. Каталог предварительно требует 1750 MiB доступной памяти после системного порога; это conservative estimate, не измерение на телефоне. Источник HTTPS pin digest, допускается только observed exact registry/CDN redirect для этого маршрута; неизвестные host, byte size или SHA отклоняются. На следующем этапе после согласия реальный GET и Range206 успешно проверены с exact SHA/фрагментом; будущие неизвестные redirect/несоответствие размера или SHA всё равно отклоняются.

- Формат Gemma официально проверен **вызовом скомпилированного llama_chat_apply_template** на pinned engine: system+user объединён в один `<start_of_turn>user` turn, `<end_of_turn>`, `<start_of_turn>model`. Нет Qwen `/no_think`/`think` токенов. BOS ровно один из metadata, `<end_of_turn>` должен быть единичным EOG; иначе `template_invalid`, без генерации непроверенного шаблона. User prompt не может вставлять special tokens из-за очистки угловых/управляющих символов.
- Условия [Gemma Terms of Use](https://gemma.ai/resources/terms/) и [Prohibited Use](https://gemma.ai/resources/prohibited-use/) применяются к модели от любого источника. Никакой автоматической загрузки или принятия договора за пользователя. Явный checkbox/полный текст условий, подтверждение права самостоятельно принять Terms; если такого права нет, не скачивайте, обычная лягушка доступна. Native noBackup acceptance receipt связывает текущего owner, хэши модели, Terms/PUP, не передаётся через переносимый экспорт, другой профиль/версия требуют нового согласия. Demo receipt только память и сбрасывается при close/forget. Реальный owner revoke использует AtomicFile.delete и fail-closed in-memory revoked set; физический отказ удаления при последующем уничтожении процесса нельзя объявлять невозможным. Никакой выдачи реальных данных взрослых/несовершеннолетних модели автоматически.
- Ранее сохранённые `frog_models_v1/q06.gguf`, q17/q4 и частичные .part **не удаляются и не перезаписываются автоматически**; старый выбор Qwen очищается. Отдельная legacy полка показывает фактические bytes, удалить старые модели можно только явным подтверждённым нажатием после native cancel ACK. Основные реакции функционируют без модели.

## Воспроизводимая проверка Gemma и границы текущего патча

**Дополнение после явного согласия владельца с Gemma Terms/Prohibited Use:** exact Gemma GGUF реально загружен из закреплённого публичного источника, полный размер и SHA256 совпали, HTTP GET и Range206 проверены. Actual native CPU inference на Linux x86_64 состоялась: production JSON, raw русский, cold/warm, actual EOG, отмена/повтор и read-only FD. Технический результат и реальные ответы, включая семантические ошибки, в `GEMMA-RUNTIME-VALIDATION.md`. Это не доказательство работы Android-устройства, точности всех ответов или достаточности 1750 MiB на телефоне. Не выдаём Gemma за надёжного учителя. Обычная лягушка доступна независимо от принятия условий.

После правомерного добровольного получения **точного** GGUF проверка хостового двигателя (Linux x86_64, CPU; текущие Android-target настройки остаются отдельными):

```bash
python3 tool/prepare_frog_engine.py
S="$PWD/.dart_tool/frog_llama_src"
B="$PWD/.dart_tool/frog_host_build"
cmake -S "$S" -B "$B" -DCMAKE_BUILD_TYPE=Release \
 -DCMAKE_C_FLAGS=-DMESHUP_VERIFIED_MODEL_FD -DCMAKE_CXX_FLAGS=-DMESHUP_VERIFIED_MODEL_FD \
 -DBUILD_SHARED_LIBS=ON -DGGML_NATIVE=OFF -DGGML_OPENMP=OFF -DGGML_LLAMAFILE=OFF \
 -DGGML_CPU_KLEIDIAI=OFF -DGGML_BACKEND_DL=OFF -DLLAMA_BUILD_COMMON=OFF \
 -DLLAMA_BUILD_TESTS=OFF -DLLAMA_BUILD_TOOLS=OFF -DLLAMA_BUILD_EXAMPLES=OFF \
 -DLLAMA_BUILD_SERVER=OFF -DLLAMA_HTTPLIB=OFF -DLLAMA_OPENSSL=OFF
cmake --build "$B" --target llama -j 3
g++ -std=c++17 -O2 -pthread android_overlay/frog_engine/frog_engine.cpp \
 -I"$S/include" -I"$S/ggml/include" -L"$B/bin" -Wl,-rpath,"$B/bin" -lllama \
 -o "$B/frog-gemma-host"
python3 tool/benchmark_frog_runtime.py "$B/frog-gemma-host" /path/to/your/authorized-exact-gemma.gguf "$B/benchmark"
```

Скрипт сам проверяет полный SHA256 и размер, не обращается к сети. Опциональный `--fd-proof` проверяет Linux DAC на временной копии, не меняет права исходного файла. Raw text диагностируется только в host CLI, не выдаётся в Android (в приложении stricter typed response). В `results.json` сохраняются реальный текст, exit code, этапы, cold/warm и время. Русские ответы проверять вручную отдельно от способности выдать JSON. Для RSS можно использовать `/usr/bin/time -v` вокруг каждого отдельного вызова хостового бинарника; это не расход памяти Android.

### Финальная проверка текущего кода

- Exact base и обе публичные ссылки `dev-unstable`, `refs/tags/v1.11.1-beta.7`: `f73dc1fff46b9a7f4528fc48c1f7f29e180c2ed6` (git ls-remote, только чтение).
- Flutter 3.50.0 stable (`ab2912035e`, engine `371f77202a`, Dart 3.14.0), зафиксированный исходный pubspec.lock: `flutter analyze --no-pub` exit 0, **0 errors, 0 warnings, 763 info** (существующий проект содержит информационные lint). Полный `flutter test --no-pub --concurrency=4` **455/455 PASS**, exit 0, 6:11. Отдельный целевой файл `test/frog2_model_events_test.dart` **15/15 PASS**, exit 0, включая live progress, cancellation/stale routes/PIN, RAM fallback, privacy gate, Gemma licensing & legacy disk handling.
- `python3 -m unittest discover -s android_overlay -p 'test_*.py'`: 19 объявленных проверок, **16 PASS / 3 skip**, exit 0; в отдельно provisioned реальном JVM/Kotlin окружении production FrogRuntimePolicy и truth исполнили **19 групп PASS**. Тесты APK payload, в т.ч. подмена Terms, отсутствие проверенного FD marker и старый активный Qwen, 3/3 PASS на синтетических APK fixtures, не подписанном APK кандидата.
- Независимая компиляция Kotlin2.2.21 target17 с реальным Android API36 android-all, Flutter embedding и lifecycle; оба JNI unit compiled с AOSP JNI header, пять JNI exports и static descriptors совпали (см. `INDEPENDENT-NATIVE.md`, `evidence/jvm-native-signatures.txt`). После последнего изменения обработки memory pressure и закрытия unexpected descriptor `FrogModels.kt` **повторно скомпилирован без diagnostics**, точный SHA256 `9fae0b0859b620119a3c672408b43d14e969c795a450a100e39ba142fce683fd`; policy SHA `cd1fa530bc966bc0cd844aaab85e55cabd175a60306fd8eb66a26132a671b34c`, JNI C++ SHA `2b8374a9ea3fe1b986100bfdc7e604785f5e886f9128f5d34eb1edab4dc36853` не изменились после независимой проверки. Native host Gemma executable успешно линкован с закреплённой patched llama.cpp; actual Gemma inference на Linux x86_64 проверена отдельным доп. экспериментом, см. `GEMMA-RUNTIME-VALIDATION.md`.
- Android `adb`, /dev/kvm и принятый/toolchain-ready Android SDK/NDK в данном окружении отсутствуют. Новые SDK-лицензии не принимались. Нет натурной проверки Android/PFD/Binder/SELinux/ARM64 linkage, runtime RAM/TTFT, signed APK, Play/App distribution. Все выводы ограничены указанными проверками.

### Блокирующий чек-лист перед выпуском

1. На отдельной ветке собрать полный Android APK в штатном CI и проверить `tool/verify_frog_apk_payload.py` на реальном arm64 APK; сравнить разрешения/isolated service с beta.7, подпись, стабильный обновлятор. Не выпускать неподписанный/непрошедший CI APK как готовый.
2. На совместимом Android с достаточной RAM, в деморежиме, подтвердить условия только при наличии права их принять. Проверить реальные GET/redirect/Range, полный SHA/размер Gemma после загрузки. Убедиться, что отказ от условия и удаление consent не запускают загрузку/модель.
3. Проверить короткие разнообразные вопросы по-русски, actual TTFT, CPU/RSS и результаты отдельных стадий (cold verify/bind/load/context/prefill/generate; warm load0). Ни одного «успешного» пустого/обрезанного JSON; обычный fallback отображается как правила. Повторить на медленном доступном устройстве, измерить реальную RAM, а не только доверять порогу в каталоге.
4. Во время каждой фазы отмена, background/PIN/logout/profile switch, ошибочный файл/ABI/low memory; новый запрос должен восстанавливаться без старого текста, старой памяти или висящего isolate. Проверить, что нет новой сетевой активности на inference и нет передачи дневниковых данных.
5. У уже скачавшего Qwen пользователя файл старой модели остался. Только явное удаление из legacy полки освобождает диск. Старый выбор не должен автоматически мигрировать согласие/веса или запускать скачивание.
6. Если любая проверка Gemma/Android не проходит, не публиковать как исправленный локальный ИИ; отключённая модель и существующий rule-based режим остаются допустимым fallback, а проблемы исправляются отдельно. Без device smoke и подтверждённого качества модели итоговый GO для релиза/широкой раздачи не выставлен.

Дополнительная попытка `flutter build bundle --debug --no-pub`: Dart `kernel_snapshot_program` **успешно завершён**, app.dill 79 445 808 B. Полная команда exit1 на `build_hooks: Android SDK could not be found`, поэтому полноценный build bundle НЕ считается собранным. Реальный `build/unit_test_assets` после 455 тестов содержит exact manifest + Terms/PUP/distribution license/Notice, все пять SHA256 совпали с исходными assets. Не APK и не подпись.
