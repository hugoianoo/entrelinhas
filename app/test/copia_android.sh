#!/bin/bash
# Toca em "Salvar" e depois no arquivo da cópia, na janela de arquivos do Android.
adb push test/fala.wav /data/local/tmp/fala.wav; adb shell chmod 644 /data/local/tmp/fala.wav
(
  while true; do
    adb shell uiautomator dump /sdcard/t.xml >/dev/null 2>&1
    adb shell cat /sdcard/t.xml > /tmp/t.xml 2>/dev/null
    python3 - <<'P'
import re,subprocess
try: s=open('/tmp/t.xml').read()
except Exception: s=''
if 'documentsui' in s:
    nos=re.findall(r'<node [^>]*>',s)
    def toca(cond):
        for n in nos:
            t=re.search(r' text="([^"]*)"',n).group(1); r=re.search(r'resource-id="([^"]*)"',n).group(1)
            if cond(t,r,n):
                a,b,c,d=map(int,re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n).groups())
                print('toque em',t,r,flush=True); subprocess.run(['adb','shell','input','tap',str((a+c)//2),str((b+d)//2)]); return True
    toca(lambda t,r,n: t.upper()=='SAVE' and 'enabled="true"' in n) or toca(lambda t,r,n: t.startswith('Entrelinhas c') and 'EditText' not in n) or print([re.search(r' text="([^"]*)"',n).group(1) for n in nos])
P
    sleep 3
  done
) &
L=$!
flutter test integration_test/copia_android_test.dart -d emulator-5554; R=$?
kill $L; exit $R
