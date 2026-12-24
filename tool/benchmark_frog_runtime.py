#!/usr/bin/env python3
"""Offline host diagnostics for a legally obtained exact Gemma GGUF.
No downloads, authentication, user data or Android/device performance claim.
Build the host engine using the pinned, patched llama.cpp as documented.
"""
import argparse,hashlib,json,os,pathlib,re,shutil,subprocess,tempfile,time
ROOT=pathlib.Path(__file__).resolve().parents[1]

def sha(file):
    with file.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()

def run(engine,model,out,proof=False):
    catalog=json.loads((ROOT/'assets/frog-models-v1.json').read_text());spec=catalog['models'][0]
    if spec['id']!='gemma1b' or model.stat().st_size!=spec['bytes'] or sha(model)!=spec['sha256']:
        raise ValueError('Not the exact signed-catalog Gemma GGUF. No unapproved model loaded.')
    out.mkdir(parents=True,exist_ok=True);results=[]
    q='Поздоровайся одним коротким предложением.';alt='Мне скучно, что можно нарисовать?'
    def case(name,argv,fds=()):
        start=time.monotonic()
        try:
            r=subprocess.run([str(x) for x in argv],stdout=subprocess.PIPE,stderr=subprocess.PIPE,pass_fds=fds,text=True,timeout=160)
            row={'id':name,'exit':r.returncode,'raw_output':r.stdout,'stderr':r.stderr}
        except subprocess.TimeoutExpired as e:row={'id':name,'exit':124,'raw_output':str(e.stdout or ''),'stderr':str(e.stderr or '')}
        row['wall_seconds']=round(time.monotonic()-start,3);row['phase_metrics']=[{k:int(v)for k,v in re.findall(r'(\w+)=(-?\d+)',l)}for l in row['stderr'].splitlines()if l.startswith('phase=')]
        row['valid_json']=[]
        for l in row['raw_output'].splitlines():
            if not l.strip():continue
            try:
                x=json.loads(l);ok=isinstance(x,dict) and set(x)=={'line','emotion','action'} and isinstance(x['line'],str) and 0<len(x['line'].strip())<=220 and not re.search(r'https?://|www\.|[\x00-\x1f\x7f<>]',x['line'],re.I) and x['emotion']in ('calm','joyful','curious','kind') and x['action']in ('nod','look','hop','rest')
            except (ValueError,TypeError):ok=False
            row['valid_json'].append(ok)
        results.append(row);(out/'results.json').write_text(json.dumps({'model_sha256':spec['sha256'],'model_bytes':spec['bytes'],'synthetic_only':True,'results':results},indent=2,ensure_ascii=False)+'\n');print(name,row['exit'],row['wall_seconds'],row['valid_json'],row['phase_metrics'],flush=True)
        return row
    for n in (1,2):case(f'cold-warm-threads-{n}',[engine,model,q,n,2])
    case('fresh-context-A-B-A',[engine,model,q,2,3,0,alt])
    case('cancel-cold-retry',[engine,model,q,2,2,25])
    for i,question in enumerate(['Почему после дождя на дороге лужи? Объясни коротко.','Мне скучно. Предложи недолгое творческое занятие.','Перефразируй: Я поднялся вверх по лестнице.']):
        # Raw diagnostic mode exists only in the host CLI; no raw output is used in the app.
        case(f'plain-russian-{i+1}',[engine,model,question,'raw',2,1])
        case(f'frog-json-{i+1}',[engine,model,question,2,1])
    if proof:
        # Never chmod the user's input file. Reproduce DAC on our own temporary copy.
        with tempfile.TemporaryDirectory(prefix='verified-fd-',dir=out)as td:
            p=pathlib.Path(td)/'copy.gguf';shutil.copyfile(model,p);fd=os.open(p,os.O_RDONLY)
            try:
                p.chmod(0)
                try:
                    with open('/proc/self/fd/'+str(fd),'rb'):pass
                    raise RuntimeError('DAC proof requires non-root process without bypass privilege')
                except PermissionError as e:
                    if e.errno!=13:raise
                case('descriptor-no-path-reopen',[engine,'--fd',fd,q,2,2],(fd,))
            finally:p.chmod(0o600);os.close(fd)
            fd=os.open(p,os.O_RDWR)
            try:case('reject-writable-descriptor',[engine,'--fd',fd,q,2,1],(fd,))
            finally:os.close(fd)
    print('Host-only raw results:',out/'results.json')
if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('engine',type=pathlib.Path);p.add_argument('model',type=pathlib.Path);p.add_argument('out',type=pathlib.Path);p.add_argument('--fd-proof',action='store_true');a=p.parse_args();run(a.engine.resolve(),a.model.resolve(),a.out.resolve(),a.fd_proof)
