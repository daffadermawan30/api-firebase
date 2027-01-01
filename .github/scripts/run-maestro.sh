#!/usr/bin/env bash
set -u

export PATH="$HOME/.maestro/bin:$PATH"

# Tunggu emulator selesai boot sepenuhnya & pastikan layar terbuka
adb wait-for-device
until [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ]; do
  sleep 2
done
sleep 5
adb shell wm dismiss-keyguard >/dev/null 2>&1 || true
adb shell input keyevent 82 >/dev/null 2>&1 || true
adb shell settings put global window_animation_scale 0 >/dev/null 2>&1 || true
adb shell settings put global transition_animation_scale 0 >/dev/null 2>&1 || true
adb shell settings put global animator_duration_scale 0 >/dev/null 2>&1 || true
adb shell settings put secure show_ime_with_hard_keyboard 0 >/dev/null 2>&1 || true

# Install APK sekaligus berikan semua runtime permission (-g) agar tidak ada popup izin yang menghalangi UI test
adb install -r -g app-release.apk
adb shell pm grant com.example.api_dart android.permission.POST_NOTIFICATIONS >/dev/null 2>&1 || true
adb shell pm grant com.example.api_dart android.permission.ACCESS_FINE_LOCATION >/dev/null 2>&1 || true

mkdir -p maestro-output

API_URL="${API_BASE_URL:-https://enchilada-dipper-fiddle.ngrok-free.dev/api}"
API_URL="${API_URL%/}"
case "$API_URL" in
  */api) HEALTH_URL="${API_URL}/health" ;;
  */api/health) HEALTH_URL="${API_URL}" ;;
  *) HEALTH_URL="${API_URL}/api/health" ;;
esac

FLOW_FILE=".maestro/smoke_test.yaml"
MAESTRO_ENV_ARGS=()

if [ -n "${TEST_EMAIL:-}" ] && [ -n "${TEST_PASSWORD:-}" ]; then
  echo "Memeriksa koneksi backend di ${HEALTH_URL}..."
  if curl -sf --max-time 10 -H "ngrok-skip-browser-warning: true" "${HEALTH_URL}" > /dev/null; then
    echo "Backend aktif! Menjalankan mode test: LOGIN + CHAT (.maestro/login_chat_test.yaml)"
    FLOW_FILE=".maestro/login_chat_test.yaml"
    CHAT_TARGET="${MAESTRO_CHAT_TARGET:-${TEST_CHAT_TARGET:-NONE}}"
    if [ -z "$CHAT_TARGET" ]; then
      CHAT_TARGET="NONE"
    fi
    MAESTRO_ENV_ARGS=(-e "TEST_EMAIL=${TEST_EMAIL}" -e "TEST_PASSWORD=${TEST_PASSWORD}" -e "TEST_CHAT_TARGET=${CHAT_TARGET}")
  else
    echo "::warning::Backend ngrok di ${HEALTH_URL} tidak dapat dijangkau. Fallback ke .maestro/smoke_test.yaml."
  fi
else
  echo "::warning::Secret MAESTRO_TEST_EMAIL / MAESTRO_TEST_PASSWORD belum diisi. Fallback ke .maestro/smoke_test.yaml."
fi

set +e
# Rekam layar aplikasi Flutter + status langkah CLI Maestro ke MP4
maestro record --local ${MAESTRO_ENV_ARGS[@]+"${MAESTRO_ENV_ARGS[@]}"} "$FLOW_FILE" 2>&1 | tee maestro-output/maestro-cli.log
MAESTRO_EXIT=${PIPESTATUS[0]}

# Salin file MP4 hasil maestro record (dari ~/.maestro/tests atau direktori kerja) ke maestro-output/
FOUND_MP4=$(find "$HOME/.maestro/tests" . -maxdepth 4 -type f -name '*.mp4' 2>/dev/null | head -n 1)
if [ -n "$FOUND_MP4" ] && [ -s "$FOUND_MP4" ]; then
  cp "$FOUND_MP4" maestro-output/maestro-recording.mp4
fi

# Fallback otomatis jika maestro record --local tidak menghasilkan MP4 di runner headless
if [ ! -s maestro-output/maestro-recording.mp4 ]; then
  echo "::warning::maestro record --local tidak menghasilkan MP4; menjalankan fallback adb screenrecord + maestro test."
  adb shell screenrecord --time-limit 180 /sdcard/maestro-recording.mp4 &
  REC_PID=$!
  sleep 2
  maestro test ${MAESTRO_ENV_ARGS[@]+"${MAESTRO_ENV_ARGS[@]}"} "$FLOW_FILE" 2>&1 | tee -a maestro-output/maestro-cli.log
  MAESTRO_EXIT=${PIPESTATUS[0]}
  adb shell pkill -2 screenrecord || true
  sleep 3
  kill "$REC_PID" 2>/dev/null || true
  adb pull /sdcard/maestro-recording.mp4 maestro-output/maestro-recording.mp4 || true
fi

# Jika gagal, simpan screenshot & hirarki UI terakhir layar emulator untuk memudahkan investigasi
if [ "$MAESTRO_EXIT" -ne 0 ]; then
  adb exec-out screencap -p > maestro-output/failure-screen.png 2>/dev/null || true
  adb shell uiautomator dump /sdcard/failure-ui.xml >/dev/null 2>&1 || true
  adb pull /sdcard/failure-ui.xml maestro-output/failure-ui.xml >/dev/null 2>&1 || true
fi

# Samarkan password di file log teks agar tidak terekspos di artifact
if [ -n "${TEST_PASSWORD:-}" ] && [ -f maestro-output/maestro-cli.log ]; then
  python3 -c 'import os, pathlib; p = pathlib.Path("maestro-output/maestro-cli.log"); p.write_text(p.read_text(errors="ignore").replace(os.environ["TEST_PASSWORD"], "********"))' || true
fi

echo "=== Ringkasan File Output Maestro (${FLOW_FILE}) ==="
ls -lh maestro-output/ || true
exit "$MAESTRO_EXIT"
