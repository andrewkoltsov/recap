#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
core=target/release/recap-core
if [[ $# -gt 0 ]]; then core=$1; fi
model=auto
if [[ $# -gt 1 ]]; then model=$2; fi
if [[ "$model" == auto ]]; then model=$("$core" --model); fi
t=$(mktemp -d "$TMPDIR/recap.XXXXXXXX")
d="$t/Calls/20261227-test"
mkdir -p "$d"
echo "$t"
swiftc Language.swift Audio.swift Simulation.swift -o "$t/simulate"
say -v Milena -o "$t/ru.aiff" 'Добрый день. Давайте обсудим проект. Анна подготовит отчёт к пятнице.'
say -v Samantha -o "$t/en.aiff" 'Please send the updated document to the team tomorrow morning.'
say -v Zosia -o "$t/pl.aiff" 'Dzień dobry. Dziękuję za spotkanie. Do zobaczenia jutro.'
afconvert -f WAVE -d LEI16@48000 -c 2 "$t/en.aiff" "$t/stereo.wav"
"$t/simulate" "$d" "$t/ru.aiff" "$t/stereo.wav" "$t/pl.aiff"
echo 'Тест с синтетической речью' > "$d/date.txt"
"$core" "$d" "$model"
cat "$t/latest.md"
afinfo "$d/mic.wav"
afinfo "$d/system.wav"
cmp "$t/latest.md" "$d/transcript.md"
grep -iq 'проект' "$t/latest.md"
grep -iq 'document' "$t/latest.md"
grep -iq 'spotkanie' "$t/latest.md"
"$core" "$d" "/no-such-model/$(basename "$model")"
echo 'OK'
mix="$t/Calls/20261228-mixed"
mkdir -p "$mix"
python3 - "$mix" <<'PY'
from pathlib import Path
import array, subprocess, sys, wave
p=Path(sys.argv[1])
def speech(voice,text):
    subprocess.run(['say','-v',voice,'-r','165','-o',str(p/'say.aiff'),text],check=True)
    subprocess.run(['afconvert','-f','WAVE','-d','LEI16@16000','-c','1',str(p/'say.aiff'),str(p/'say.wav')],check=True)
    with wave.open(str(p/'say.wav')) as w:
        x=array.array('h',w.readframes(w.getnframes()))
    nonzero=[i for i,v in enumerate(x) if abs(v)>120]
    return x[max(0,nonzero[0]-400):nonzero[-1]+400].tobytes()
r,e="Milena","Samantha"
mic=b'\0'*8000+b'\0'*960
for voice,phrase in [(r,'Давай проверим'),(e,'pull request'),(r,'и запустим'),(e,'integration tests'),(r,'перед релизом.')]:
    mic+=speech(voice,phrase)+b'\0'*960
sys_audio=b'\0'*(len(mic)+12000)+speech(r,"Хорошо, я проверю результаты завтра утром.")
for name,a in [('mic',mic),('system',sys_audio)]:
    (p/(name+'.wav')).write_bytes(bytes(44)+a+bytes(6400))
(p/'date.txt').write_text('Смешанная речь')
PY
RECAP_LANGUAGE=ru RECAP_DATE="Тест" "$core" "$mix" "$model"
cat "$t/latest.md"
cmp "$t/latest.md" "$mix/transcript.md"
grep -iq 'pull request' "$mix/transcript.md"
grep -iq 'integration tests' "$mix/transcript.md"
grep -q 'перед релизом' "$mix/transcript.md"
# Echo suppression is off unless asked for. Reruns reuse the cached words, and a stale
# echo.md goes away while the audio stays untouched.
cp "$mix/mic.wav" "$t/mic.copy"
echo stale > "$mix/echo.md"
RECAP_LANGUAGE=ru RECAP_DATE="Тест" "$core" "$mix" "$model"
test ! -e "$mix/echo.md"
RECAP_ECHO=1 RECAP_LANGUAGE=ru RECAP_DATE="Тест" "$core" "$mix" "$model"
grep -q 'перед релизом' "$mix/transcript.md"
cmp "$mix/mic.wav" "$t/mic.copy"
echo "OK · RU + EN · echo setting"
# A second session, distinct from the first and without any cached transcript.
eng="$t/Calls/20261229-mixed"
mkdir -p "$eng"
cp "$mix/mic.wav" "$mix/system.wav" "$eng/"
RECAP_LANGUAGE=en RECAP_DATE="Test" "$core" "$eng" "$model"
grep -q '# Conversation · Test' "$eng/transcript.md"
grep -q 'Me · microphone' "$eng/transcript.md"
grep -q 'Others · system audio' "$eng/transcript.md"
grep -q '# Разговор · Тест' "$mix/transcript.md"
grep -q 'Я · микрофон' "$mix/transcript.md"
grep -q 'Остальные · система' "$mix/transcript.md"
cmp "$eng/transcript.md" "$t/latest.md"
python3 - "$eng" "$mix" <<'PY'
from pathlib import Path
import sys
def speech(p):
    lines=(Path(p)/"transcript.md").read_text().splitlines()
    return [l.split("** — ",1)[1] for l in lines if l.startswith("**[")]
en,ru=map(speech,sys.argv[1:])
assert en==ru and len(en)>=2,(en,ru)
print("Same speech in both locales:",en)
PY
for lang in ru en;do
    empty="$t/Calls/empty-$lang"
    mkdir -p "$empty";touch "$empty/mic.wav" "$empty/system.wav"
    if RECAP_LANGUAGE="$lang" "$core" "$empty" "$model" 2>"$empty/error";then exit 1;fi
    if [[ "$lang" == en ]];then grep -q 'No audio data' "$empty/error"
    else grep -q 'Нет аудиоданных' "$empty/error";fi
done
cmp "$eng/transcript.md" "$t/latest.md"
echo "OK · en + ru · transcript language · errors · latest.md"
