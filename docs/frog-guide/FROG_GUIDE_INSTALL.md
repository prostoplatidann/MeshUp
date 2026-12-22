# Применение: выберите **один** патч

Верхний архив содержит два независимых полных патча с бинарными файлами. **Не накладывайте их один за другим.** Патчи рассчитаны на указанные SHA репозитория [prostoplatidann/MeshUp](https://github.com/prostoplatidann/MeshUp). В репозиторий не отправлялись коммиты, PR или изменения.

| Цель | Патч | База |
| --- | --- | --- |
| Актуальная Android-разработка | `frog-guide.patch` | [dev-unstable, 10bfd2fa658526ca9c0eb9853923c35018e9cdaa](https://github.com/prostoplatidann/MeshUp/tree/10bfd2fa658526ca9c0eb9853923c35018e9cdaa), 1.11.1-beta.1+42 |
| Отдельный iOS-демопорт | `frog-guide-ios.patch` | [ios-meshup, 0b96c3eb14bac0de55b853887fdf1bf45652fe8a](https://github.com/prostoplatidann/MeshUp/tree/0b96c3eb14bac0de55b853887fdf1bf45652fe8a), 1.10.0-beta.11+38 |

На момент проверки main был 1.8.0+16, Dev – 1.10.0-beta.2; последний стабильный Android-тег v1.11.0 (1.11.0+40) старше взятой Android-беты. GitHub помечает [1.11.0](https://github.com/prostoplatidann/MeshUp/releases/tag/v1.11.0) как Latest, а [1.11.1-beta.1](https://github.com/prostoplatidann/MeshUp/releases/tag/v1.11.1-beta.1) как Pre-release. Не применяйте патч к этим другим деревьям вслепую. Номер версии в обоих патчах не менялся.

## Android: пример для чистой локальной копии

Положите распакованный патч **рядом** с каталогом MeshUp и в корне репозитория выполните:

```sh
git status --short
git switch -c frog-guide-android 10bfd2fa658526ca9c0eb9853923c35018e9cdaa
git apply --check ../frog-guide.patch
git apply ../frog-guide.patch
flutter pub get --enforce-lockfile
flutter analyze --no-pub
flutter test --no-pub
python3 tool/check_frog_art.py
```

Первая команда должна показать пустой рабочий каталог. На Windows для последней команды подойдёт `py -3` вместо `python3` (понадобится Pillow, только для проверки иллюстраций). Используйте Flutter **3.50.0** как в CI проекта; каноническая Android-сборка сначала генерирует Flutter-оболочку для Android, затем применяет `python3 android_overlay/apply_overlay.py` и собирает APK. Ресурсы нужно накладывать **после** генерации оболочки: иначе останутся стандартные иконки Flutter. См. шаги в `.github/workflows/build-apk.yml`.

## iOS

В отдельной чистой копии создайте локальную ветку от iOS SHA из таблицы, проверьте и примените **frog-guide-ios.patch** теми же двумя командами. В macOS CI / на Mac сначала сформируйте iOS Runner по инструкции проектной `.github/workflows/build-ios-simulator.yml`; из корня:

```sh
python3 tool/apply_ios_brand.py
flutter pub get --enforce-lockfile
flutter test --no-pub
flutter build ios --simulator --debug --no-codesign --no-pub
```

Это демопорт: патч не включает живой вход iOS, подпись, сертификат или публикацию. Debug-сборка симулятора не является приложением для установки на физический iPhone.

## Проверить глазами / воспроизвести превью

Открыть демодневник → Профиль → Знакомство с приложением → Начать знакомство сначала. Затем нажимать выделенные **настоящие** элементы; для мини-туров вернуться в тот же пункт. Не нужно менять виртуальные оценки или подписки.

Тестовый маршрут не добавлен в меню: `flutter test --no-pub test/frog_demo_flow_test.dart`. При заданной переменной окружения `FROG_CAPTURE_DIR` этот **тест**, не приложение, сохраняет PNG из Flutter движка (встроенные демоданные). Позы можно пересобрать исходным `artwork/frog-guide/process.py` рядом с `source.png` (Pillow + NumPy) и сопоставить с `assets/frog_guide/frames/`. Брендовые варианты: `python3 tool/make_frog_icons.py artwork/brand/meshup-logo.png --project .` (на iOS-ветке добавить `--ios`).

Если нужно убрать ещё не изменённый вручную патч, сначала проверьте `git apply -R --check ../frog-guide.patch` (либо iOS-файл), затем `git apply -R` с тем же файлом. Не сбрасывайте чужие изменения.
