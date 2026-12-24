"""Build-time only: install pinned llama.cpp source in .dart_tool, never fetch a runtime binary."""
import hashlib,io,os,pathlib,shutil,sys,tarfile,tempfile,urllib.request
ROOT=pathlib.Path(__file__).resolve().parents[1]
REV='0c1f39a9ae68d502bc73b2901e6985ae9f4557a1'
SHA='a369b9a3647701722eeade6dd17272ff02d65fb8b0de96d0861a1c19c86d0c44'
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
        if target.exists():shutil.rmtree(target)
        tree.rename(target)
    return target
if __name__=='__main__':print(prepare(sys.argv[1] if len(sys.argv)>1 else None))
