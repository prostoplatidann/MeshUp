# Проверка исправления FD loader для MeshUp Frog Guide

Из ревизии llama.cpp `0c1f39a9ae68d502bc73b2901e6985ae9f4557a1` (tar.gz SHA256 `a369b9a3647701722eeade6dd17272ff02d65fb8b0de96d0861a1c19c86d0c44`) извлечены точные исходники. Ветка приложения не публиковалась. Изменены только `tool/prepare_frog_engine.py` и новый `tool/frog_verified_fd.patch`, SHA патча `6934105bb729383426f2e9c0f9a0d4b03b60542855baca3a9912641f5d27544a`. Подготовитель проверяет SHA исходного архива, патча и двух исходных файлов до/после; GNU patch без fuzz, без fallback. При отрицательном тесте подмены патча/исходника и повторном применении отказал, штатный exact archive применился. Python >=3.11 и GNU patch требуются для сборки в Linux CI.

## Интерфейс и ограничения

В Android CMake после `add_subdirectory` для pinned llama необходимо `target_compile_definitions(ggml-base PRIVATE MESHUP_VERIFIED_MODEL_FD)` и `target_compile_definitions(llama PRIVATE MESHUP_VERIFIED_MODEL_FD)`. Это не код для произвольной загрузки файлов. Только строго внутренний marker `meshup-verified-fd:<каноническое неотрицательное десятичное int FD>`, `rb`, уже открытый read-only regular descriptor. Не открывает путь через `/proc/self/fd`, не вызывает chmod, не изменяет sandbox, SELinux, разрешения или манифест. Сначала `F_DUPFD_CLOEXEC`, затем `fcntl(F_GETFL)`, `fstat`, отклонение writable/nonregular/O_PATH/O_DIRECT, `lseek(0)` и `fdopen("rb")`; закрытие FILE закрывает только duplicate. Для marker запрещены split paths и `split.count>1`, отключён direct I/O. Обычные пути идут в прежний код `fopen`.

**Критический контракт:** dup делит open-file-description offset, поэтому original FD должен оставаться живым и читать его параллельно нельзя. В llama.cpp GGUF metadata `FILE` закрывается перед следующим `llama_file`; reset offset перед каждым открытием. Native mutex/worker single-flight и завершённое перед передачей хэширование обеспечивают этот контракт на стороне приложения. Только main account process проверяет точный SHA и размер ранее разрешённой модели и передаёт именно этот read-only PFD; marker не является проверкой SHA сам по себе. Пользовательские строки/Prompt не должны превращаться в имена файлов или marker. Android isolatedService остаётся обязательным для модели; никаких новых разрешений.

## Доказательства

Проверено не от root (UID1000; в эксперименте capabilities отсутствовали), Linux x86_64. CMake 3.31.6, g++, только target llama CPU (shared libs). Отдельно `fd-check.py` вызвал реальный `ggml_fopen` через ctypes — восемь проверок PASS: chmod000 блокирует обычный путь, symlink, `/proc/self/fd` reopen; pattern принимает только существующий корректный regular RO FD, duplicate CLOEXEC, файловый offset сброшен, закрытие duplicate не закрывает original; writable, read-write, pipes, dir, O_PATH, symlink O_PATH NOFOLLOW, non-rb modes, malformed/overflow/closed numbers, reserved filenames/symlinks с malformed marker — отказ. Normal paths работают как раньше. `patch-verification.json` — четыре проверки exact apply/rejection.

Реальная official Qwen3 .6B Q8_0 (639 446 688 B, SHA256 `9465e63a22add5354d9bb4b99e90117043c7124007664907259bd16d043bb031`) загружена дважды: обычным путём и через read-only FD parent → child process (`pass_fds`), при chmod000 и подтверждённом EACCES errno13 reopen `/proc/self/fd`. Последний вызов попросил direct I/O, native log подтвердил `mmap = true, direct_io = false`. Реальный inference на обоих путях дал ровно одинаковые 8 greedy token IDs `[26338,22621,128440,1959,67879,70895,131138,45077]`. Normal 2.867s, FD 2.664s (не систематический benchmark). Модель после теста возвращена в исходный режим доступа 0644. Explicit split list и искусственный корректный заголовок GGUF `split.count=2` через read-only denied FD отклонены **с точными новыми сообщениями запрета**. Все 4 model scenarios PASS; логи при упаковке обезличены только по абсолютному workspace path. Нет реальных аккаунтов или данных школьников.

Shared library SHA (host Linux, не включены в ZIP и не Android APK):
- `libllama.so.0.0.0`: `028e4352201217cc64dbc2bba8f7a2fdd7716f35a012070e270ce038eb2b7829`
- `libggml-base.so.0.9.5`: `b795f941031a3b3b64a39ea196b103b987413cbd2ea6da489bd7edae4085a1a6`

## Воспроизведение на Linux

1. Проверить origin commit приложения, применить оба `tool` файла. `python3 tool/prepare_frog_engine.py <проверенный официальный source.tar.gz>` создаёт source с patch; его SHA подтверждается внутри. Скопировать полученное `.dart_tool/frog_llama_src` в `llama/` рядом с `fd-check.py`. Не модифицировать исследовательскую или production модель.
2. Создать `tmp/`, `models/`; положить exact публичный Q8_0 файл как `models/q06-Q8_0.gguf` (SHA и размер выше; скачивание только с `https://huggingface.co/Qwen/Qwen3-0.6B-GGUF/resolve/23749fefcc72300e3a2ad315e1317431b06b590a/Qwen3-0.6B-Q8_0.gguf`). Не включать веса в Git.
3. Собрать pinned host CPU target:

```bash
cmake -S llama -B build -DCMAKE_BUILD_TYPE=Release \
 -DCMAKE_C_FLAGS=-DMESHUP_VERIFIED_MODEL_FD -DCMAKE_CXX_FLAGS=-DMESHUP_VERIFIED_MODEL_FD \
 -DBUILD_SHARED_LIBS=ON -DGGML_NATIVE=OFF -DGGML_OPENMP=OFF -DGGML_LLAMAFILE=OFF \
 -DGGML_CPU_KLEIDIAI=OFF -DGGML_BACKEND_DL=OFF -DLLAMA_BUILD_COMMON=OFF \
 -DLLAMA_BUILD_TESTS=OFF -DLLAMA_BUILD_TOOLS=OFF -DLLAMA_BUILD_EXAMPLES=OFF \
 -DLLAMA_BUILD_SERVER=OFF -DLLAMA_HTTPLIB=OFF -DLLAMA_OPENSSL=OFF
cmake --build build --target llama -j 3
python3 fd-check.py
g++ -std=c++17 -O2 model_fd_smoke.cpp -Illama/include -Illama/ggml/include \
 -Lbuild/bin -Wl,-rpath,"$PWD/build/bin" -lllama -o model_fd_smoke
python3 model-fd-check.py
```

В production flag задаётся только двум конкретным targets вместо глобальных host compile flags. Linux проверка воспроизводит DAC отказ при reopen, но **не доказывает Android SELinux, Binder passing, реальные ARM64 NDK библиотеки, работу модели на телефоне/разрешения Android**. Перед выпуском отдельно протестировать signed APK на реальном устройстве, сохранённый и переданный через Binder прочитанный SHA-верифицированный read-only PFD, isolated UID, mmap, timeouts/cancellation, выход из приложения и очистку профиля. Не распространять неподтверждённое APK как проверенное. Модели/библиотеки/архив llama.cpp не включены в этот ZIP.
