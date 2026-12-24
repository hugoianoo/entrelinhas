#!/bin/bash
# Abre o app num celular Android simulado, com senha, e confere bloqueio e tela inicial.
set -u
adb shell locksettings set-pin 1234
adb install -r build/app/outputs/flutter-apk/app-release.apk || exit 1
adb logcat -c
abrir() { adb shell am start -n app.entrelinhas/com.hugo.entrelinhas.MainActivity; }
tela() { adb shell uiautomator dump /sdcard/t.xml >/dev/null 2>&1; adb shell cat /sdcard/t.xml; }
abrir; sleep 25
echo "--- antes da senha"; tela | grep -o 'content-desc="[^"]*"\|text="[^"]*"' | sort -u | head -20
tela | grep -q "Como foi o seu dia" && { echo "FALHOU: abriu sem senha"; exit 1; }
for i in 1 2 3; do
  adb shell input text 1234; adb shell input keyevent 66; sleep 8
  T=$(tela); echo "--- depois da senha ($i)"; echo "$T" | grep -o 'content-desc="[^"]*"\|text="[^"]*"' | sort -u | head -30
  echo "$T" | grep -q "Como foi o seu dia" && OK=1 && break
done
adb shell pidof app.entrelinhas || echo "processo morreu"
adb logcat -d | grep -E "FATAL|AndroidRuntime|flutter|UnsatisfiedLink" | tail -40
[ "${OK:-0}" = 1 ] || exit 1
echo "--- volta depois de 40 s fora: tem de pedir a senha"
adb shell input keyevent 3; sleep 40; abrir; sleep 6
tela | grep -q "Como foi o seu dia" && { echo "FALHOU: voltou sem senha"; exit 1; }
echo TUDO CERTO
