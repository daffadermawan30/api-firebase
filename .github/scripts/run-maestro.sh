#!/usr/bin/env bash
set -u

export PATH="$HOME/.maestro/bin:$PATH"
adb wait-for-device
adb install -r app-release.apk
mkdir -p maestro-output

set +e
# Rekam layar aplikasi Flutter + status langkah CLI Maestro ke MP4
maestro record --local .maestro/smoke_test.yaml 2>&1 | tee maestro-output/maestro-cli.log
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
  maestro test .maestro/smoke_test.yaml 2>&1 | tee -a maestro-output/maestro-cli.log
  MAESTRO_EXIT=${PIPESTATUS[0]}
  adb shell pkill -2 screenrecord || true
  sleep 3
  kill "$REC_PID" 2>/dev/null || true
  adb pull /sdcard/maestro-recording.mp4 maestro-output/maestro-recording.mp4 || true
fi

echo "=== Ringkasan File Output Maestro ==="
ls -lh maestro-output/ || true
exit "$MAESTRO_EXIT"
