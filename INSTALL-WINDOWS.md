# Сборка и установка с Windows-ПК (бесплатно)

Приложение `MChat` («Мы Chat» + «Мы Облако») собирается в `.ipa` только на macOS или в облаке GitHub Actions.
На Windows-ПК можно подготовить исходники, собрать IPA в CI и установить его на iPhone через Sideloadly с бесплатным Apple ID.

## 1. Сборка IPA бесплатно (GitHub Actions, macOS-раннер)

1. Загрузите содержимое папки `mchat-ios/` в репозиторий GitHub (ветка `main`). Workflow уже лежит в `.github/workflows/ios-build.yml`.
2. Вкладка **Actions → iOS build (IPA) → Run workflow**, `export_method = development`.
3. По завершении скачайте артефакт **MChat-unsigned-ipa** (внутри `dist/MChat-unsigned.ipa`), переименуйте в `MChat.ipa` и положите в `dist\MChat.ipa` рядом с проектом.
   - Для сборки без подписи секреты не нужны. Job `signed-ipa` требует платный Apple Developer ($99/год) и секреты репозитория (`BUILD_CERTIFICATE_BASE64`, `P12_PASSWORD`, `MOBILEPROVISION_BASE64`, `PROVISIONING_PROFILE_SPECIFIER`, `DEVELOPMENT_TEAM`, `KEYCHAIN_PASSWORD`, `BUNDLE_ID`, `SIGN_IDENTITY`).

## 2. Сборка на Mac (Xcode, без сертификата)

```bash
brew install xcodegen
xcodegen generate
xcodebuild -project MChat.xcodeproj -scheme MChat -configuration Release -sdk iphoneos \
  -derivedDataPath build CODE_SIGNING_ALLOWED=NO build
mkdir -p dist/Payload && cp -R build/Build/Products/Release-iphoneos/MChat.app dist/Payload/
cd dist && zip -r MChat.ipa Payload
```

Либо открыть `MChat.xcodeproj` в Xcode, выбрать свою команду (бесплатный Apple ID) и установить на подключённый iPhone (подпись живёт 7 дней).

## 3. Установка с этого Windows-ПК (Sideloadly + бесплатный Apple ID)

Нужны один раз:
- **Apple Devices** из Microsoft Store (ставит драйвер и службу `Apple Mobile Device Service`);
- **Sideloadly** с https://sideloadly.io (установка под администратором);
- кабель и iPhone с включённым «Доверять этому компьютеру».

Затем:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\install-ios-windows.ps1 -Ipa dist\MChat.ipa
```

Скрипт проверяет компоненты, запускает Sideloadly с IPA. В Sideloadly: Apple ID (бесплатный), пароль и код 2FA вводятся **только в самом Sideloadly** — скрипты и приложение их не видят. После установки на iPhone: Настройки → Основные → VPN и управление устройством → доверять разработчику.

Ограничения бесплатного Apple ID: подпись 7 дней (потом переустановить), максимум 3 приложения на устройстве, 10 новых ID в неделю. На Linux бесплатная установка на iPhone невозможна.

## 4. Архив для других устройств

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\build-install-kit.ps1
```

Создаёт `dist\mchat-ios-install-kit.zip` — исходники, workflow, скрипты и документацию (без IPA и секретов). На другом компьютере распакуйте архив и повторите шаги 1–3.

## 5. Проверка проекта

```powershell
node scripts\check-project.mjs
```

Проверяет `Info.plist`, JSON, пути из `project.yml`, баланс скобок Swift, дубликаты типов, ссылки тестов. Компиляция Swift на Windows недоступна — полная проверка только на macOS/CI (`xcodebuild test`).
