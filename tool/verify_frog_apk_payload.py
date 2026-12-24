"""Check the real packaged byte layout after Flutter builds; never a runtime smoke test."""
from pathlib import Path
import hashlib, struct, sys, zipfile

ROOT = Path(__file__).resolve().parents[1]
ABIS = {"arm64-v8a":(2,183),"armeabi-v7a":(1,40)}
def verify(archive, expected, manifest):
    expected=set(expected)
    if not expected or expected - ABIS.keys():
        raise ValueError("Unexpected APK CPU architecture list")
    with zipfile.ZipFile(archive) as apk:
        names=apk.namelist()
        if len(set(names)) != len(names): raise ValueError("Duplicate APK paths")
        if any(n.lower().endswith((".gguf",".safetensors")) for n in names): raise ValueError("Model weights must not ship in APK")
        if any("flutter_assets/assets/books/" in n and n.lower().endswith((".txt",".epub",".fb2")) for n in names): raise ValueError("App must not ship a new book collection")
        folder="assets/flutter_assets/assets/"
        if apk.read(folder+"frog-models-v1.json") != Path(manifest).read_bytes(): raise ValueError("APK model manifest differs from checked source")
        if b"Permission is hereby granted" not in apk.read(folder+"LLAMA-LICENSE.txt"): raise ValueError("Missing embedded llama.cpp MIT notice")
        paths={s.split("/")[1]:s for s in names if s.startswith("lib/") and s.endswith("/libmeshup_frog.so")}
        if set(paths)!=expected: raise ValueError("Frog native library ABI mismatch")
        for abi,path in paths.items():
            src=apk.read(path)
            if len(src)<64 or src[:4]!=b"\x7fELF" or src[5]!=1 or (src[4],struct.unpack_from("<H",src,18)[0])!=ABIS[abi]:
                raise ValueError("Wrong ELF header for "+abi)
            stub=b"meshup_frog_unsupported_abi\0" in src
            if stub!=(abi=="armeabi-v7a"): raise ValueError("32-bit fallback marker mismatches ABI "+abi)
            for entry in ("answer","cancel","ticket"):
                if ("Java_ru_meshup_meshup_1app_FrogNative_"+entry).encode()+b"\0" not in src:
                    raise ValueError("Missing JNI entrypoint "+entry+" for "+abi)
        return sorted(paths)
if __name__=="__main__":
    result=verify(sys.argv[1],sys.argv[2:],ROOT/"assets/frog-models-v1.json")
    print("Verified packaged Frog ELF/JNI, manifest and license. No model or book collection. ABIs: "+", ".join(result))
