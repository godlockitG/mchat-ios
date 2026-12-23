# Мы Chat — нативное iOS-приложение (SwiftUI, iOS 16+)

Нативный iPhone-клиент мессенджера «Мы Chat» (без WebView/TWA), совместимый с сервером
`/home/now24/portal/messenger_app.py` и паритетный Android-версии 3.2 (`/home/now24/mchat-native`)
и веб-версии (`/home/now24/portal/static/messenger`).

## Структура

```
project.yml                 XcodeGen-проект (приложение + unit-тесты)
Resources/Info.plist        разрешения, версии, фоновая загрузка (без ATS-исключений)
Resources/Assets.xcassets   AccentColor, пустой AppIcon (см. «Иконка приложения»)
App/                        MChatApp, AppDelegate, AppState (сессия/маршрут/тема), RootView
Core/
  API/                      APIClient (URLSession + async/await), Multipart, APIError
  Models/                   модели сервера, парсеры JSON ([String: Any]), PickedFile
  Storage/                  KeychainStore, CookieJar, SessionStore, ImageSupport
  SSE/                      SSEParser, SSEClient, EventStreamController, NotificationService, BackgroundRefresh
  Theme/                    Appearance (палитры/акценты/иконки/шрифты 1-в-1 с Android), Components
  Update/                   Updater + parseUpdateInfo (latest.json)
  Util/                     форматирование, capitalizeMessageStart, имена voice-*/circle-*, календарная математика
Features/
  Auth/                     LoginView (вход, 2FA, регистрация по инвайту, «Запомнить пароль»)
  Chats/                    ChatsView (аватар в шапке, поиск, фильтры, непрочитанные), NewChatSheet, SearchField
  Chat/                     ChatView (история/опрос 1.5 c/меню ⋮/свайп назад), MessageBubbleView, MessageAttachmentsView, ChatSheets
  Composer/                 ComposerView, ComposerRecorder (голос/кружок), Recorders (AVAudioRecorder, AVCaptureSession+AVAssetWriter), PollDialog, MediaImport
  Stickers/                 StickerData (категории/порядок групп), StickerPanelView, StickerShare (карточка набора, лист «Поделиться»)
  Media/                    MediaSupport (GIF/WebP, LoopingVideoView, ZoomScrollView), PlayerView (AVPlayer+контролы), ImageViewerView, FileViewerView (PDFKit/текст/Share), GalleryView, ChatSearchView
  Settings/                 SettingsView (один экран), AppearanceSectionView, NotificationsSectionView, AccountSections (2FA/сессии/токены), UpdateSectionView
  Calendar/                 CalendarContent (сетка месяца, события дня, ближайшие 30 дней, CRUD, ICS)
  Profile/                  ProfileView
Tests/MChatTests/           XCTest: парсеры, палитры/акценты, утилиты, порядок стикеров, latest.json, multipart
```

## Сборка на macOS / Xcode

> Установка на iPhone через USB с этого Linux-ПК (GitHub Actions → подписанный IPA → `ideviceinstaller`)
> подробно описана в **[INSTALL.md](INSTALL.md)**. Файлы для этого: `.github/workflows/ios-build.yml`
> и `scripts/install-ios-usb.sh` (`dist/MChat.ipa`).

Требуется macOS с Xcode 15+ (iOS 16+ SDK) и XcodeGen. На Linux-хосте этого окружения
Xcode/`swift`/`xcodebuild` отсутствуют — сборка здесь **не выполнялась** (см. «Проверка»).

```bash
brew install xcodegen
cd mchat-ios
xcodegen generate
open MChat.xcodeproj
```

В Xcode:
1. Цель **MChat** → Signing & Capabilities → выбрать свою Team (или вписать `DEVELOPMENT_TEAM`
   в `project.yml`), при необходимости сменить `PRODUCT_BUNDLE_IDENTIFIER` (по умолчанию
   `ru.now28.mchat`).
2. Подключить iPhone (iOS 16+) или симулятор, нажать Run.
3. Тесты: `xcodebuild -scheme MChat -destination 'platform=iOS Simulator,name=iPhone 15' test`
   (или ⌘U в Xcode).

Сборка из CLI:

```bash
xcodegen generate
xcodebuild -scheme MChat -destination 'generic/platform=iOS Simulator' build
```

При первой генерации Xcode скачает зафиксированные SPM-пакеты (нужен интернет).

## Зависимости и обоснование

Системные фреймворки: SwiftUI, Combine, Foundation, Security (Keychain), AVFoundation,
PhotosUI, UniformTypeIdentifiers, UserNotifications, BackgroundTasks, PDFKit, UIKit.

Единственные сторонние пакеты (обе версии зафиксированы `exactVersion` в `project.yml`):

| Пакет | Версия | Зачем |
| --- | --- | --- |
| `SDWebImageSwiftUI` | `2.2.6` | загрузка/кэш изображений с Cookie, анимированные GIF/WebP, управление воспроизведением (`isAnimating`), пауза вне экрана в Lazy-контейнерах |
| `SDWebImageWebPCoder` | `0.14.6` | декодер WebP (включая анимированный): UIKit/`UIImage(data:)` WebP не читает, а сервер отдаёт аватары/стикеры в WebP/анимированном WebP |

Видео-стикеры (WebM/MP4) и кружки проигрываются системным `AVPlayer`/`AVPlayerLayer`
(WebM на iOS не поддерживается AVFoundation — такие стикеры показываются как обычные
видео-вложения или не анимируются; см. «Известные ограничения»).

## Ключевые решения (варианты → выбор)

1. **Сеть**: `URLSession` + async/await + собственная обёртка `APIClient` и `CookieJar`
   (вариант с Alamofire отклонён: лишняя зависимость ради 20 методов).
2. **Медиа**: системные AVFoundation/PhotosUI/PDFKit + SPM только для WebP/GIF-анимации
   (вариант «только системные фреймворки» отклонён: без декодера WebP аватары и стикеры
   в WebP не отображаются; вариант с Kingfisher эквивалентен, выбран SDWebImage из-за
   готового `customLoopCount`/`isAnimating` и связки с WebP-кодером).
3. **Push**: SSE `/api/messenger/events` (URLSession bytes) + локальные уведомления
   `UNUserNotificationCenter`, пока приложение живо, плюс best-effort `BGAppRefreshTask`
   (`/updates/all`), плюс резервный канал ntfy (сервер уже умеет ntfy; в настройках —
   тема/копировать/проверить). Полноценный APNs-push требует серверного endpoint и ключа
   `.p8` — это отдельная серверная задача; здесь он честно не заявляется.

## Безопасность

- База: `https://godlockitserv.duckdns.org`, только HTTPS, ATS-исключений нет.
- Cookie `portal_session` (и остальные cookie сервера) хранятся в **Keychain** (`CookieJar`),
  дублируются в `HTTPCookieStorage` для системных загрузчиков и отправляются заголовком
  `Cookie` только на хост приложения (`fileUrl`/`authorizedRequest` проверяют хост).
- «Запомнить пароль»: логин и пароль — только в Keychain; при выключенном переключателе
  пароль удаляется из Keychain. В `UserDefaults` секретов нет (только темы, курсоры SSE,
  флаги).
- `AVURLAsset` получает cookie через `AVURLAssetHTTPCookiesKey`; SDWebImage — через
  `SDWebImageDownloader.shared.setValue(_:forHTTPHeaderField: "Cookie")`; прямые загрузки —
  через `URLSession` с тем же заголовком.
- Cookie/пароли/токены не логируются и не выводятся в UI (кроме одноразового показа
  созданного API-токена бота по кнопке).
- 401 → `AppState.handleUnauthorized()`: очистка Keychain-cookie и курсоров, остановка SSE,
  переход на экран входа с сообщением. 403/429/прочие ошибки показываются текстом сервера
  (для 429 добавляются оставшиеся попытки/просьба подождать).
- Проверка обновлений идёт отдельной `ephemeral`-сессией без cookie пользователя.
- Валидация на клиенте повторяет серверные ограничения (пустое имя/логин, опрос 2–10
  вариантов, файл стикера ≤ 8 МБ, аватар ≤ 5 МБ, формат дня рождения, ЧЧ:ММ, HTTPS-ссылка
  обновления).

## Разрешения (Info.plist)

| Ключ | Зачем |
| --- | --- |
| `NSMicrophoneUsageDescription` | голосовые сообщения и кружки |
| `NSCameraUsageDescription` | видеосообщения-кружки (`circle-*.mp4`) |
| `NSPhotoLibraryUsageDescription` | выбор фото/GIF/видео для отправки и аватара (PhotosPicker) |
| `NSPhotoLibraryAddUsageDescription` | сохранение просмотренного фото в медиатеку |
| `UIBackgroundModes: fetch` + `BGTaskSchedulerPermittedIdentifiers` | best-effort `BGAppRefreshTask` |

Уведомления запрашиваются через `UNUserNotificationCenter.requestAuthorization` при входе
(если включены) и по переключателю в настройках.

## Уведомления: что реально работает

- **Приложение открыто** (foreground/active): `EventStreamController` держит SSE
  `/api/messenger/events?after=…&del_after=…` (перезапуск при штатном закрытии ~55 c и с
  экспоненциальным backoff 1.5→30 c; при 401 — выход на вход). Для каждого нового сообщения
  проверяются: `mine`/свой `user_id`, mute чата (`chats.mute_until`), открытый чат
  (`AppState.setActiveChat`), `notify_mode` (`all`/`mentions`/`mute`), тихие часы,
  затем `UNUserNotificationCenter` показывает локальный баннер; дедупликация по `message_id`.
- **Приложение в фоне, но живо**: SSE приостанавливается (`scenePhase == .background`);
  планируется `BGAppRefreshTask` (идентификатор `ru.now28.mchat.refresh`, не раньше чем через
  15 минут). Когда iOS решит его запустить, выполняется один запрос `/updates/all` с теми же
  правилами и локальными уведомлениями. Это **best-effort**, не гарантированный push.
- **Приложение убито**: уведомлений нет. Для гарантированной доставки нужен APNs: ключ
  `.p8`, серверный endpoint, отправка `apns-topic`/`apns-push-type` и регистрация
  device-токена (`didRegisterForRemoteNotificationsWithDeviceToken`) — отдельная серверная
  задача, в этой работе не выполнялась.
- **Резерв ntfy**: сервер уже отправляет ntfy-уведомления; в настройках приложения видны
  тема и базовый URL, есть копирование и «Проверить ntfy» (`POST /ntfy/test`). Пользователь
  может подписаться на тему в приложении ntfy из App Store.

## Обновление приложения

Кнопка «Проверить обновления» читает
`https://godlockitserv.duckdns.org/static/messenger/updates/latest.json`, валидирует
`versionCode/versionName/url/https/sha256/size`, сравнивает `versionCode` с
`CFBundleVersion` (сейчас `15`, версия `3.2` — совпадает с актуальным Android-манифестом,
поэтому ложного предложения обновиться нет). Если `versionCode` больше — показываются
заметки/размер и кнопка «Открыть страницу обновления» (HTTPS-ссылка открывается в браузере).
APK не скачивается и не устанавливается; для iOS в манифесте должна появиться ссылка
TestFlight/App Store и номер сборки iOS.

## Проверка: что проверено и что нет

Хост Linux: `which swift xcodebuild xcodegen` — команд нет, Swift-компилятор отсутствует.
Поэтому:

**Проверено на Linux (статически):**
- `Resources/Assets.xcassets/**/Contents.json` и `Resources/Info.plist` парсятся как
  JSON/plist; `project.yml` — как YAML (если доступен PyYAML) и визуально по схеме XcodeGen.
- Структура всех `.swift`-файлов: сбалансированные скобки/кавычки, отсутствие пустых
  файлов, дубликатов типов; сверка списка используемых путей API с `messenger_app.py`.
- Секреты: в репозитории нет ключей/паролей/сертификатов; cookie и пароль пишутся только
  через `KeychainStore`.
- Unit-тесты написаны (XCTest), но **не запускались**.

**Не проверено (нужен Mac/Xcode и устройство/симулятор):**
- Компиляция Swift и линковка SPM-пакетов (`xcodebuild -scheme MChat -destination
  'generic/platform=iOS Simulator' build`), запуск unit-тестов.
- Работа API, SSE, Keychain, уведомлений, записи голоса/кружка (камера/микрофон),
  AVPlayer, PhotosPicker, PDFKit, зума, свайпов, VoiceOver/Dynamic Type.
- Анимация анимированного WebP/GIF на устройстве (API SDWebImage выбраны по документации
  версии 2.2.6; фактическое поведение `customLoopCount(1)`/`isAnimating` не запускалось).

## Покрытие API (`Core/API/APIClient.swift`)

`POST /login`, `/register`, `/logout`; `GET /me`, `/users?q=`, `/chats`; `POST /chats`,
`/chats/group`; `GET /messages?chat_id&before`, `/updates?chat_id&after&del_after`,
`/updates/all?init=1|after`, `/events` (SSE); `POST /messages` (multipart: `chat_id`,
`text`, `reply_to`, `files`, `sticker=1`, `sticker_id`), `/messages/<id>/edit`,
`DELETE /messages/<id>`, `/messages/<id>/forward`, `/messages/<id>/react`, `/read`,
`/typing`, `/polls`, `/polls/<id>/vote`, `/polls/<id>/close`; `POST /chats/<id>/mute`,
`/chats/<id>/leave`; `GET /search?q=`, `/chats/<id>/gallery`, `/file/<id>` (скачивание),
`/profile/<uid>`, `/avatars`, `/avatar/<uid>` (через SDWebImage), `/calendar?month=`,
`/calendar.ics`; `POST /avatar`, `/profile`, `/calendar`, `/calendar/<id>`,
`DELETE /calendar/<id>`; `GET/POST /settings`, `POST /ntfy/test`, `/2fa/setup`,
`/2fa/enable`, `/2fa/disable`; `GET /sessions`, `POST /sessions/logout-all`;
`GET/POST /bot/tokens`, `DELETE /bot/tokens/<id>`; `GET /stickers`,
`POST /stickers/packs`, `PATCH/DELETE /stickers/packs/<id>`, `/stickers/packs/<id>/upload`,
`/stickers/packs/<id>/share`, `/stickers/<id>` (DELETE), `GET /stickers/share/<token>`,
`/stickers/share/<token>/<sid>` (через SDWebImage), `POST /stickers/share/<token>/add`.

## Известные ограничения

- **Push**: без APNs в фоне/после убийства приложения уведомлений нет (см. выше); ntfy —
  резерв. Для APNs нужна серверная доработка (не входила в задачу; `/home/now24/portal`
  не изменялся).
- **WebM-стикеры**: AVFoundation не воспроизводит WebM; поддержка зависит от кодека в
  конкретном файле. GIF/WebP/MP4-стикеры поддерживаются; анимация WebP не проверена на
  устройстве.
- **Иконка приложения**: iOS не позволяет менять иконку на домашнем экране без
  альтернативных AppIcon-наборов и подтверждения пользователя. 7 вариантов из Android
  реализованы как выбор фирменного значка внутри приложения (бейдж/шапка/настройки);
  `AppIcon.appiconset` пуст — перед публикацией добавьте PNG 1024×1024 (без прозрачности).
- **Ориентация**: только портретная (как у телефона); iPad не целевой (TARGETED_DEVICE_FAMILY=1).
- **Шифрование E2E**: сервер его отключил; сообщения с `enc` показываются как «Зашифрованное
  сообщение (не поддерживается)» (как в Android).
- **Порядок чатов/реакции других пользователей** подтягиваются при перезагрузке истории
  или по действиям (сервер `/updates` отдаёт только новые сообщения, удаления, `read_upto`
  и `typing` — как в Android).
- **Сервер не менялся** (`/home/now24/portal` и `/home/now24/mchat-native` не тронуты),
  поэтому план отката для сервера не требуется; при проблемах iOS-клиента достаточно не
  выпускать сборку/откатить тег приложения.

## Мы Облако (облако файлов)

В приложении есть раздел «Мы Облако» (кнопка с облаком в шапке списка чатов):
вход в аккаунт облака, файловый менеджер (папки, хлебные крошки, сортировка, фильтр по типу, поиск),
просмотр и скачивание файлов (Quick Look + «Поделиться»), загрузка файлов чанками, создание папок,
переименование, удаление, общий доступ к папкам (пользователи и права чтение/запись/удаление),
публичные ссылки (создать/скопировать/закрыть/удалить), список «Доступно мне».

Код: `Core/API/CloudAPI.swift`, `Features/Cloud/CloudView.swift`, тесты `Tests/MChatTests/CloudParsingTests.swift`.
Сборка и установка с Windows — см. `INSTALL-WINDOWS.md`, проверка — `node scripts/check-project.mjs`.

## Следующие шаги

1. На Mac: `xcodegen generate`, сборка, прогон `MChatTests`, проверка на симуляторе и
   устройстве (вход, чат, запись голоса/кружка, стикеры GIF/WebP, плеер).
2. Добавить AppIcon 1024×1024 и (при желании) альтернативные иконки.
3. Для фоновых push: отдельная серверная задача APNs (ключ `.p8`, endpoint, device-токены
   в `/api/messenger/push/*`) и включение `aps-environment` + `registerForRemoteNotifications`.
