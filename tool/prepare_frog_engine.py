"""Build-time only: install pinned llama.cpp source in .dart_tool, never fetch a runtime binary."""
import hashlib,io,os,pathlib,shutil,subprocess,sys,tarfile,tempfile,urllib.request
ROOT=pathlib.Path(__file__).resolve().parents[1]
REV='0c1f39a9ae68d502bc73b2901e6985ae9f4557a1'
SHA='a369b9a3647701722eeade6dd17272ff02d65fb8b0de96d0861a1c19c86d0c44'
# The patch and both exact before/after source files are separately pinned.
# Linux Android CI has GNU patch; no fuzzy patching or fallback to another source.
PATCH_SHA='6934105bb729383426f2e9c0f9a0d4b03b60542855baca3a9912641f5d27544a'
FD_PATCH_BEFORE={'ggml/src/ggml.c': '544550f065aa124184935887aec82eb30395e5cdd461e856212178c54c2c1f06', 'src/llama-model-loader.cpp': '2783929016f6ab8a2f7cdb2149cacbead2d41bb416b40a9f526be4810ab5d2b2'}
FD_PATCH_AFTER={'ggml/src/ggml.c': '479a98d9ca88d45ec31a1ca6929aace252d230bd435d68fb1d817ce2279f1290', 'src/llama-model-loader.cpp': '9b6d1dd573279ccd846d414067d6a90a6a2abfce2ecd8034432fa812bca81042'}
def digest_file(path):
    with path.open('rb') as f:
        return hashlib.file_digest(f,'sha256').hexdigest()
def apply_verified_fd_patch(tree):
    patch_path=ROOT/'tool/frog_verified_fd.patch'
    if digest_file(patch_path)!=PATCH_SHA:
        raise ValueError('verified FD patch checksum mismatch')
    for name,expected in FD_PATCH_BEFORE.items():
        if digest_file(tree/name)!=expected:
            raise ValueError('verified FD patch source mismatch: '+name)
    subprocess.run(['patch','--batch','--forward','--fuzz=0','-p1','-i',str(patch_path)],cwd=tree,check=True)
    for name,expected in FD_PATCH_AFTER.items():
        if digest_file(tree/name)!=expected:
            raise ValueError('verified FD patch result mismatch: '+name)
def prepare(source=None):
    target=ROOT/'.dart_tool/frog_llama_src'
    target.parent.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=target.parent) as tmp:
        tmp=pathlib.Path(tmp)
        f=tmp/'archive';h=hashlib.sha256();n=0
        with (open(source,'rb') if source else urllib.request.urlopen('https://codeload.github.com/ggml-org/llama.cpp/tar.gz/'+REV,timeout=60)) as inp,f.open('wb') as out:
            while b:=inp.read(1024*1024):
                n+=len(b)
                if n>64*1024**2:raise ValueError('oversize source')
                h.update(b);out.write(b)
        if h.hexdigest()!=SHA:raise ValueError('source checksum mismatch')
        tree=tmp/'tree';tree.mkdir()
        with tarfile.open(f,'r:gz') as arc:
            for m in arc:
                p=pathlib.PurePosixPath(m.name)
                if p.is_absolute() or '..' in p.parts or not p.parts or p.parts[0]!='llama.cpp-'+REV:raise ValueError('bad path')
                if not(m.isdir() or m.isreg()):continue
                dest=tree.joinpath(*p.parts[1:])
                if m.isdir():dest.mkdir(parents=True,exist_ok=True)
                else:
                    dest.parent.mkdir(parents=True,exist_ok=True)
                    with arc.extractfile(m) as fi,dest.open('wb') as fo:shutil.copyfileobj(fi,fo)
        apply_verified_fd_patch(tree)
        if target.exists():shutil.rmtree(target)
        tree.rename(target)
    return target
if __name__=='__main__':print(prepare(sys.argv[1] if len(sys.argv)>1 else None))
