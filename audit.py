"""Reproduce the macOS dependency inventory. Python 3.11+, after build.sh."""
import csv, hashlib, json, os, re, subprocess, tomllib
from pathlib import Path
os.chdir(Path(__file__).parent)
dst=Path("licenses")
src=dst/"sources"
def read(*cmd):return subprocess.check_output(cmd,text=True)
def sha(f):return hashlib.sha256(f.read_bytes()).hexdigest()
def metadata(*args):return json.loads(read("cargo","metadata","--format-version","1","--locked","--offline",*args))
target="aarch64-apple-darwin"
allmeta=metadata()
graph=metadata("--filter-platform",target)
active={p["name"] for p in graph["packages"] if p["source"]}
tree=read("cargo","tree","--locked","--offline","--target",target,"-e","normal,build")
(dst/"cargo-tree.txt").write_text(tree.replace(str(Path.cwd()),"."))
lock={p["name"]:p for p in tomllib.loads(Path("Cargo.lock").read_text())["package"] if "source" in p}
pkgs={p["name"]:p for p in allmeta["packages"] if p["source"]}
assert set(pkgs)==set(lock) and len(lock)==21 and len(active)==19, "Review dependencies before updating notices"
assert set(lock)-active=={"serde","serde_derive"}
headers=["package","version","scope","declared SPDX","included license files","registry","upstream","sha256"]
rows=[]
notices=[]
def notice(title,body):notices.append("\n"+"="*70+"\n"+title+"\n\n"+body.strip()+"\n")
text=Path("Models.swift").read_text()
for slug,revision in [("parakeet-ultra","a1539be1b849ea7463b88343e5277b373d0c4ea9"),("parakeet-tdt-0.6b-v3","d8d8c32cb2017c57e5307767343e97870f8a7f53")]:
    repo=slug+"-gguf"
    lfs=(src/(repo+"-"+slug+"-Q8_0.gguf.lfs.txt")).read_text()
    assert all(v in text.replace("_","") for v in [revision,lfs.split("sha256:")[1].split()[0],lfs.split("size ")[1].strip()])
    notice("handy-computer/"+repo+" · CC BY 4.0","https://huggingface.co/handy-computer/"+repo+"/tree/"+revision+"\n\n"+(src/(repo+"-NOTICE")).read_text()+"\n"+lfs)
cc=src/"parakeet-ultra-gguf-LICENSE"
assert sha(cc)==sha(src/"parakeet-tdt-0.6b-v3-gguf-LICENSE")
notice("CC BY 4.0 · both transcription models",cc.read_text())
name="diar_streaming_sortformer_4spk-v2.1"
revision="60ebab3ef7cae9869be0abcde13360347e96ba03"
repo=name+"-gguf"
lfs=(src/(repo+"-"+name+"-Q8_0.gguf.lfs.txt")).read_text()
assert all(v in text.replace("_","") for v in [revision,lfs.split("sha256:")[1].split()[0],lfs.split("size ")[1].strip()])
notice("handy-computer/"+repo+" · NVIDIA Open Model License · optional speaker model","https://huggingface.co/handy-computer/"+repo+"/tree/"+revision+"\n\n"+(src/(repo+"-NOTICE")).read_text()+"\n"+lfs+"\n"+(src/(repo+"-LICENSE")).read_text())
for name,p in sorted(pkgs.items()):
    d=Path(p["manifest_path"]).parent
    blob=d.parents[2]/"cache"/d.parent.name/(d.name+".crate")
    assert sha(blob)==lock[name]["checksum"] and p["version"]==lock[name]["version"]
    assert p["license"] in {"MIT","MIT OR Apache-2.0","Unlicense OR MIT","(MIT OR Apache-2.0) AND Unicode-3.0"}
    scope="lock only" if name not in active else "build / proc-macro"
    if name in {"log","thiserror","transcribe-cpp","transcribe-cpp-types","transcribe-cpp-sys"}:scope="normal"
    url="https://crates.io/crates/"+name+"/"+p["version"]
    docs=sorted(f for f in d.iterdir() if f.is_file() and f.name.startswith(("LICENSE","UNLICENSE","NOTICE","COPYING")))
    assert docs
    rows.append([name,p["version"],scope,p["license"]," ".join(f.name for f in docs),url,p["repository"],sha(blob)])
    for f in docs:notice(d.name+" / "+f.name+" · "+url,f.read_text())
with (dst/"cargo.csv").open("w",newline="") as out:
    w=csv.writer(out);w.writerow(headers);w.writerows(rows)
sys=Path(pkgs["transcribe-cpp-sys"]["manifest_path"]).parent
sha1=json.loads((sys/".cargo_vcs_info.json").read_text())["git"]["sha1"]
assert sha1=="fcdf11ce393741db1bf7a84c9d3b6d74c6684866"
base="https://github.com/handy-computer/transcribe.cpp/blob/"+sha1+"/"
for f in ["THIRD-PARTY-LICENSES.md","ggml/LICENSE","src/third_party/silero_vad/LICENSE","src/third_party/miniz/LICENSE"]:
    notice(base+f,(sys/f).read_text())
notice("llamafile SGEMM · "+base+"ggml/src/ggml-cpu/llamafile/sgemm.cpp","\n".join(l.removeprefix("// ") for l in (sys/"ggml/src/ggml-cpu/llamafile/sgemm.cpp").read_text().splitlines()[:21]))
for name,title in [
    ("llama","Unicode data and algorithms via llama.cpp · https://github.com/ggml-org/llama.cpp/blob/master/LICENSE"),
    ("unicode","Unicode Character Database · https://www.unicode.org/license.txt"),
    ("boost","Sleef adaptation · Copyright Naoki Shibata and contributors · https://www.boost.org/LICENSE_1_0.txt"),
    ("yarn","YaRN · https://github.com/jquesnelle/yarn/blob/master/LICENSE"),
    ("arm","Arm optimized routines · Copyright (c) 2019-2022, Arm Limited. · MIT option · https://github.com/ARM-software/optimized-routines/blob/master/LICENSE")]:
    notice(title,(src/(name+".txt")).read_text())
Path("Notices.txt").write_text("""Recap · Credits and Licenses / Авторы, источники и лицензии

These terms cover third-party components. Recap’s own code is under the MIT License, see LICENSE.
See licenses/cargo.csv for the package inventory and licenses/Rust-library.html for Rust notices.
Models are obtained separately. Recap leaves the weights unchanged.
NVIDIA created Parakeet TDT 0.6B v3. Moondream post-trained Parakeet Ultra.
handy-computer converted the models to GGUF and quantized them to Q8_0.
Both transcription models use CC BY 4.0. No endorsement is implied.
The optional speaker model, NVIDIA Streaming Sortformer 4spk v2.1, was also converted by handy-computer.
Licensed by NVIDIA Corporation under the NVIDIA Open Model License. Sources and original notices follow.

Эти условия относятся к сторонним компонентам. Собственный код Recap доступен по лицензии MIT, см. LICENSE.
Перечень пакетов и их ролей находится в licenses/cargo.csv. Уведомления для стандартной библиотеки Rust и compiler_builtins находятся в licenses/Rust-library.html и соседних текстовых файлах.

Модели загружаются отдельно. Recap не меняет веса.
NVIDIA — Parakeet TDT 0.6B v3, https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3
Moondream — Parakeet Ultra, дообученная версия модели NVIDIA, https://huggingface.co/moondream/parakeet-ultra
handy-computer — преобразование в GGUF, квантование Q8_0, https://huggingface.co/handy-computer
Лицензия обеих моделей распознавания CC BY 4.0, https://creativecommons.org/licenses/by/4.0/
Необязательная модель разделения голосов — NVIDIA Streaming Sortformer 4spk v2.1, https://huggingface.co/nvidia/diar_streaming_sortformer_4spk-v2.1
Её лицензия — NVIDIA Open Model License.
Авторы не заявляли о поддержке Recap. Ниже приведены исходные NOTICE и условия без изменений.
"""+"".join(notices))
target_dir=Path(allmeta["target_directory"])
linkmap=(target_dir/"recap-worker.map").read_text()
objects=re.findall(r"^\[ *\d+\] .*?/lib(\w+)-[0-9a-f]+\.rlib\(([^)]+)\)",linkmap,re.M)
assert objects and not any("onnx" in item.lower() for row in objects for item in row)
(dst/"worker-objects.txt").write_text("".join(f"{lib}  {obj}\n" for lib,obj in objects))
print(len(lock),"registry packages,",len(active),"in target tree,",len(objects),"rlib inputs")
