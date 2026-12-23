# Установка «Мы Chat» на iPhone через этот ПК по USB

## Главное, что нужно понимать

- На этом ПК стоит **Linux (Debian)**, а нативное iOS-приложение можно **собрать и подписать только на macOS с Xcode**.
- Linux-ПК по USB-кабелю может **только установить уже готовый и подписанный `MChat.ipa`** (через `usbmuxd` + `libimobiledevice`/`ideviceinstaller`).
- Поэтому схема такая:

```
[GitHub Actions: macOS-раннер]  --сборка и подпись-->  MChat.ipa
        (или Mac с Xcode)                                   |
                                                            v
                                  этот Linux-ПК --USB-кабель--> iPhone
                                  (scripts/install-ios-usb.sh)
```

Для подписи нужен **платный Apple Developer Program** (99 $/год): именно он позволяет выпустить
`.ipa`, который ставится на iPhone по кабелю (профиль Development или Ad Hoc с UDID вашего iPhone).
Бесплатный Apple ID так не умеет — его вариант описан в конце.

Все файлы для этой схемы уже лежат в проекте:

- `.github/workflows/ios-build.yml` — сборка на macOS-раннере GitHub: тесты, неподписанный IPA
  (для диагностики) и **подписанный IPA**, если добавлены секреты;
- `scripts/install-ios-usb.sh` — установка `dist/MChat.ipa` на iPhone по USB с этого ПК;
- `dist/` — сюда кладётся скачанный `MChat.ipa`.

---

## Что понадобится

1. iPhone с iOS 16+ и кабель с передачей данных.
2. Аккаунт **Apple Developer Program** (платный) и доступ к `developer.apple.com`.
3. Аккаунт GitHub (публичный репозиторий — бесплатные минуты macOS-раннеров; приватный — тоже
   можно, но расходует минуты аккаунта).
4. Этот ПК с интернетом и правами `sudo` (для установки утилит USB).

---

## Шаг 1. Подготовить этот ПК и узнать UDID iPhone

На iPhone включите **Режим разработчика**:
`Настройки → Конфиденциальность и безопасность → Режим разработчика → включить → перезагрузить`.

На ПК (Debian/Ubuntu):

```bash
cd /home/now24/mchat-ios
sudo apt-get update
sudo apt-get install -y usbmuxd libimobiledevice-utils ideviceinstaller unzip
```

Подключите iPhone кабелем, нажмите **«Доверять»** на экране телефона и выполните:

```bash
idevicepair pair          # если ещё не сопрягали
idevice_id -l             # покажет UDID подключённого iPhone (40 символов)
ideviceinfo -k DeviceName
ideviceinfo -k ProductVersion
```

Скопируйте **UDID** — он понадобится для профиля подписи.

Если `idevice_id -l` пуст: проверьте кабель (не «только зарядка»), разблокируйте телефон,
переподключите кабель, попробуйте `sudo systemctl restart usbmuxd`.

---

## Шаг 2. Подготовить сертификат и профиль в Apple Developer

Войдите на `developer.apple.com` → **Certificates, Identifiers & Profiles**.

1. **Identifiers → +** → App ID → Bundle ID, например `ru.имя.mchat` (Explicit). Запомните его —
   он же будет в переменной `BUNDLE_ID`.
2. **Devices → +** → вставьте UDID из шага 1 (имя любое, например `My iPhone`).
3. **Сертификат** (делается на этом Linux-ПК через openssl):
   ```bash
   mkdir -p ~/mchat-signing && cd ~/mchat-signing
   openssl req -new -newkey rsa:2048 -nodes -keyout ios.key -out ios.csr -subj "/CN=MChat iOS"
   cat ios.csr
   ```
   Скопируйте содержимое `ios.csr` (от `-----BEGIN CERTIFICATE REQUEST-----` до конца), на сайте:
   **Certificates → +** →
   - для установки по кабелю с профилем **Development**: выберите **Apple Development**;
   - для профиля **Ad Hoc**: выберите **Apple Distribution**.
   Загрузите CSR, скачайте `ios_development.cer` / `ios_distribution.cer`, затем на ПК:
   ```bash
   # имя файла замените на скачанное
   openssl x509 -in ios_development.cer -inform DER -out cert.pem -outform PEM
   openssl pkcs12 -export -inkey ios.key -in cert.pem -out cert.p12 -name "Apple Development" -passout pass:ПАРОЛЬ_ОТ_P12
   base64 -w0 cert.p12 > cert.b64
   ```
   (для Apple Distribution — `-name "Apple Distribution"` и свой пароль).
4. **Profiles → +**:
   - Development → выберите App ID → сертификат **Apple Development** → устройство(а) (отметьте свой
     iPhone) → имя профиля, например `MChat Dev` → Generate → Download
     (`MChat_Dev.mobileprovision`);
   - либо Ad Hoc → App ID → **Apple Distribution** → устройства → имя `MChat AdHoc` → Download.
   На ПК:
   ```bash
   base64 -w0 MChat_Dev.mobileprovision > profile.b64
   ```
5. **Membership Details** (`developer.apple.com/account` → Membership details): скопируйте **Team ID**
   (10 символов).

Файлы `ios.key`, `cert.p12`, `*.b64` — секретные. Не коммитьте их в git (они уже в `.gitignore`).

---

## Шаг 3. Загрузить проект на GitHub и добавить секреты

```bash
cd /home/now24/mchat-ios
git init -b main
git add .
git commit -m "MChat iOS 3.2"
# создайте пустой репозиторий на github.com (например, mchat-ios), затем:
git remote add origin https://github.com/ВАШ_ЛОГИН/mchat-ios.git
git push -u origin main
```

В репозитории: **Settings → Secrets and variables → Actions**.

**Secrets** (New repository secret):

| Имя | Значение |
| --- | --- |
| `BUILD_CERTIFICATE_BASE64` | содержимое файла `cert.b64` |
| `P12_PASSWORD` | пароль от `cert.p12` |
| `MOBILEPROVISION_BASE64` | содержимое файла `profile.b64` |
| `PROVISIONING_PROFILE_SPECIFIER` | имя профиля на сайте, например `MChat Dev` |
| `DEVELOPMENT_TEAM` | Team ID (10 символов) |
| `KEYCHAIN_PASSWORD` | любой случайный пароль (используется только внутри раннера) |

**Variables** (вкладка Variables, New repository variable):

| Имя | Значение |
| --- | --- |
| `BUNDLE_ID` | ваш App ID, например `ru.имя.mchat` (если не задать — `ru.now28.mchat`) |
| `SIGN_IDENTITY` | `Apple Development` (для профиля Development) или `Apple Distribution` (для Ad Hoc) |

---

## Шаг 4. Собрать IPA в GitHub Actions

1. В репозитории: **Actions → iOS build (IPA) → Run workflow**.
2. `export_method`: `development` (профиль Development + `Apple Development`) или `ad-hoc`
   (профиль Ad Hoc + `Apple Distribution`).
3. Дождитесь окончания job **signed-ipa**. Если секреты не заданы, он просто напишет notice,
   а job **test-and-unsigned** всё равно проверит компиляцию, тесты и соберёт неподписанный
   `MChat-unsigned.ipa` (его нельзя поставить на обычный iPhone).
4. Скачайте artifact **MChat-signed-ipa** (zip), распакуйте и положите `MChat.ipa` в
   `/home/now24/mchat-ios/dist/MChat.ipa`.

Если сборка упала — скачайте логи job (или artifact), пришлите текст ошибки: исправлю код.

---

## Шаг 5. Установка на iPhone с этого ПК по USB

1. iPhone разблокирован, подключён кабелем, «Режим разработчика» включён, на запрос — «Доверять».
2. На ПК:
   ```bash
   cd /home/now24/mchat-ios
   bash scripts/install-ios-usb.sh --install-deps
   # при повторных запусках (пакеты уже стоят):
   bash scripts/install-ios-usb.sh
   # или явно указать файл:
   bash scripts/install-ios-usb.sh dist/MChat.ipa
   ```
   Скрипт сам найдёт iPhone, покажет его имя/iOS/UDID и установит `dist/MChat.ipa` через
   `ideviceinstaller` (на iOS 17+, если `ideviceinstaller` не справится, — через `pymobiledevice3`,
   если он установлен: `pipx install pymobiledevice3`; для iOS 17+ иногда нужен
   `sudo pymobiledevice3 remote tunneld` в отдельном терминале).

---

## Шаг 6. Первый запуск на iPhone

1. Если при открытии пишется о недоверенном разработчике:
   **Настройки → Основные → VPN и управление устройством → «Apple Development: …» → Доверять**.
2. Убедитесь, что включён **Режим разработчика** (Настройки → Конфиденциальность и безопасность).
3. Откройте «Мы Chat», разрешите **микрофон, камеру, фото, уведомления**, войдите под своим
   логином (сервер `https://godlockitserv.duckdns.org` уже зашит в приложение).

Срок действия: Development/Ad Hoc профиль — 1 год (затем пересобрать и переустановить).
Бесплатный Apple ID, если бы он использовался, — 7 дней.

---

## Частые проблемы

| Симптом | Что делать |
| --- | --- |
| `idevice_id -l` пусто | Кабель только для зарядки? Другой USB-порт; разблокировать iPhone; `sudo systemctl restart usbmuxd`; переподключить кабель |
| Нет окна «Доверять» | Переподключить кабель, разблокировать телефон, сбросить «Настройки → Основные → Перенос или сброс iPhone → Сбросить настройки геолокации и конфиденциальности» (сбрасывает и доверие к компьютерам) |
| `ideviceinstaller` завершился ошибкой | IPA подписан профилем без UDID этого iPhone / истёк профиль / не тот сертификат (Development ↔ Ad Hoc); на iOS 17+ — `pymobiledevice3 apps install dist/MChat.ipa` (и `sudo pymobiledevice3 remote tunneld`) |
| Приложение не запускается, «Недоверенный разработчик» | Настройки → Основные → VPN и управление устройством → Доверять |
| «Режим разработчика» не появляется | Он виден только после подключения к компьютеру/Xcode; на iOS 16+ появляется в Настройки → Конфиденциальность и безопасность после первой попытки установки/подключения |
| Workflow `signed-ipa` ничего не собрал | Не заданы секреты подписи (см. шаг 3) — в логе будет notice |
| Ошибка экспорта `No profiles for ... were found` | `PROVISIONING_PROFILE_SPECIFIER` должен точно совпадать с именем профиля на сайте; `BUNDLE_ID` — с App ID; профиль должен включать UDID телефона |

---

## Если платного Apple Developer нет

- **Mac + бесплатный Apple ID:** `xcodegen generate`, открыть `MChat.xcodeproj`, выбрать свой Apple ID
  в Signing & Capabilities, подключить iPhone кабелем и нажать Run. Приложение работает 7 дней,
  затем переустановка. Это единственный бесплатный способ, и ему нужен Mac.
- **Windows/Mac + бесплатный Apple ID:** собрать неподписанный IPA (artifact `MChat-unsigned-ipa`
  из этого workflow) и переподписать его бесплатным Apple ID в программе Sideloadly/AltStore —
  но эти программы не работают на Linux, и срок тоже 7 дней.
- **На Linux с бесплатным Apple ID** подписать и установить IPA нельзя: бесплатная подпись требует
  взаимодействия с сервисами Apple, которое реализовано только в Xcode/Sideloadly/AltStore.
