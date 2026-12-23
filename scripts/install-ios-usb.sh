#!/usr/bin/env bash
# Установка подписанного MChat.ipa на iPhone с Linux-ПК по USB-кабелю.
#
# ВАЖНО: скрипт только УСТАНАВЛИВАЕТ уже подписанный .ipa (сборка и подпись выполняются
# на macOS/Xcode или в GitHub Actions — см. INSTALL.md). На Linux собрать iOS-приложение нельзя.
#
# Использование:
#   bash scripts/install-ios-usb.sh [путь/к/MChat.ipa] [--install-deps]
# По умолчанию берётся dist/MChat.ipa.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
IPA=""
INSTALL_DEPS=0

usage() {
  cat <<'USAGE'
Использование: bash scripts/install-ios-usb.sh [путь/к/MChat.ipa] [--install-deps]

  --install-deps   установить системные пакеты (usbmuxd, libimobiledevice-utils,
                   ideviceinstaller, unzip) через sudo apt-get
  -h, --help       эта справка

Порядок:
  1) На iPhone включите «Режим разработчика» (Настройки → Конфиденциальность и
     безопасность → Режим разработчика) и перезагрузите телефон.
  2) Подключите iPhone кабелем к этому ПК и нажмите «Доверять» на экране iPhone.
  3) Запустите скрипт. Подписанный .ipa должен лежать в dist/MChat.ipa
     (или укажите путь аргументом).
USAGE
}

for arg in "$@"; do
  case "$arg" in
    --install-deps) INSTALL_DEPS=1 ;;
    -h|--help) usage; exit 0 ;;
    *) if [ -z "$IPA" ]; then IPA="$arg"; fi ;;
  esac
done

if [ -z "$IPA" ]; then
  if [ -f "$ROOT_DIR/dist/MChat.ipa" ]; then
    IPA="$ROOT_DIR/dist/MChat.ipa"
  else
    IPA="$ROOT_DIR/dist/MChat.ipa"
  fi
fi
if [ ! -f "$IPA" ] && [ -f "$ROOT_DIR/$IPA" ]; then IPA="$ROOT_DIR/$IPA"; fi

echo "=== Мы Chat · установка .ipa на iPhone по USB ==="

if [ ! -s "$IPA" ]; then
  cat <<EOF
❌ Не найден файл: $IPA

Что нужно сделать:
  1. Собрать и подписать IPA (на Mac с Xcode или в GitHub Actions — см. INSTALL.md).
  2. Положить его сюда: $ROOT_DIR/dist/MChat.ipa
  3. Повторить: bash scripts/install-ios-usb.sh

Неподписанный IPA (MChat-unsigned.ipa) на обычный iPhone не устанавливается.
EOF
  exit 1
fi

if command -v unzip >/dev/null 2>&1; then
  if ! unzip -l "$IPA" 2>/dev/null | grep -qE "Payload/[^/]+\.app/Info\.plist"; then
    echo "❌ Файл $IPA не похож на .ipa (нет Payload/*.app/Info.plist)."
    exit 1
  fi
fi

install_deps() {
  if ! command -v apt-get >/dev/null 2>&1; then
    echo "❌ apt-get не найден. Установите вручную: usbmuxd, libimobiledevice-utils, ideviceinstaller, unzip."
    exit 1
  fi
  echo "🔧 Устанавливаю системные пакеты (потребуется пароль sudo)…"
  sudo apt-get update
  sudo apt-get install -y usbmuxd libimobiledevice-utils ideviceinstaller unzip
}

need_tools=0
for t in idevice_id ideviceinfo idevicepair ideviceinstaller; do
  if ! command -v "$t" >/dev/null 2>&1; then need_tools=1; fi
done
if [ "$need_tools" -eq 1 ]; then
  if [ "$INSTALL_DEPS" -eq 1 ]; then
    install_deps
  else
    cat <<'EOF'
❌ Не установлены утилиты libimobiledevice (idevice_id, ideviceinfo, idevicepair, ideviceinstaller).

Установите их одной командой:
  sudo apt-get update && sudo apt-get install -y usbmuxd libimobiledevice-utils ideviceinstaller unzip

или запустите скрипт с флагом:
  bash scripts/install-ios-usb.sh --install-deps
EOF
    exit 1
  fi
fi

# usbmuxd нужен для связи с iPhone по USB. В Debian/Ubuntu он обычно запускается udev/системой.
if command -v systemctl >/dev/null 2>&1; then
  if ! systemctl is-active --quiet usbmuxd 2>/dev/null; then
    echo "ℹ️  Служба usbmuxd не активна — пробую запустить (может потребоваться sudo)…"
    sudo systemctl start usbmuxd 2>/dev/null || true
  fi
fi

echo "⏳ Подключите iPhone кабелем и нажмите «Доверять» на экране iPhone (ожидание до 90 с)…"
UDID=""
DEADLINE=$((SECONDS + 90))
while [ "$SECONDS" -lt "$DEADLINE" ]; do
  UDID="$(idevice_id -l 2>/dev/null | head -1 || true)"
  if [ -n "$UDID" ]; then
    if idevicepair -u "$UDID" validate >/dev/null 2>&1; then
      break
    fi
    idevicepair -u "$UDID" pair >/dev/null 2>&1 || true
  fi
  sleep 2
  UDID=""
done

if [ -z "$UDID" ]; then
  cat <<'EOF'
❌ iPhone не найден или не подтверждено доверие.

Проверьте:
  • кабель поддерживает передачу данных (не только зарядку), телефон разблокирован;
  • на экране iPhone нажато «Доверять» (если окно не появлялось — переподключите кабель);
  • включён «Режим разработчика»: Настройки → Конфиденциальность и безопасность →
    Режим разработчика → включить → перезагрузить iPhone (iOS 16+);
  • служба usbmuxd запущена: sudo systemctl start usbmuxd; диагностика: idevice_id -l
EOF
  exit 1
fi

NAME="$(ideviceinfo -u "$UDID" -k DeviceName 2>/dev/null || echo 'iPhone')"
VER="$(ideviceinfo -u "$UDID" -k ProductVersion 2>/dev/null || echo '?')"
echo "📱 Найдено устройство: $NAME (iOS $VER)"
echo "   UDID: $UDID  (нужен для регистрации устройства в профиле подписи)"

echo "📦 Устанавливаю $IPA …"
set +e
ideviceinstaller -u "$UDID" install "$IPA"
RC=$?
set -e

if [ "$RC" -ne 0 ]; then
  if command -v pymobiledevice3 >/dev/null 2>&1; then
    echo "↪️  ideviceinstaller не справился (частая ситуация на iOS 17+), пробую pymobiledevice3…"
    if ! pymobiledevice3 apps install "$IPA"; then
      echo "❌ pymobiledevice3 не смог установить IPA."
      echo "   Для iOS 17+ может понадобиться туннель: в отдельном терминале запустите"
      echo "   'sudo pymobiledevice3 remote tunneld' и повторите установку."
      exit 1
    fi
  else
    cat <<'EOF'
❌ ideviceinstaller не смог установить IPA.

Частые причины:
  • IPA не подписан или подпись/профиль не включают UDID этого iPhone;
  • iOS 17+ — попробуйте pymobiledevice3:
      pipx install pymobiledevice3   (или: python3 -m pip install --user pymobiledevice3)
      # для iOS 17+ в отдельном терминале: sudo pymobiledevice3 remote tunneld
      pymobiledevice3 apps install dist/MChat.ipa
  • на iPhone не включён «Режим разработчика».
EOF
    exit 1
  fi
fi

cat <<'EOF'

✅ Готово, приложение установлено.

На iPhone:
  1. Если при первом запуске появляется предупреждение о разработчике:
     Настройки → Основные → VPN и управление устройством → «Разработчик Apple ID» → Доверять.
  2. Убедитесь, что включён «Режим разработчика» (Настройки → Конфиденциальность и
     безопасность → Режим разработчика).
  3. Откройте «Мы Chat», разрешите микрофон, камеру, фото и уведомления, войдите в аккаунт.

Срок действия подписи: бесплатный Apple ID — 7 дней, платный Apple Development/Ad Hoc — 1 год.
EOF
