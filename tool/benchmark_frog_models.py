#!/usr/bin/env python3
"""Measure the exact offline production sampler on Linux, one child at a time; no network."""
import os,sys,pathlib,time,json,tempfile,subprocess
exe,folder,out=sys.argv[1:4];models=sys.argv[4:] or [p.name for p in pathlib.Path(folder).glob('*.gguf')]
queries=['Почему при резком торможении рюкзак движется вперёд? Одно короткое предложение.','Не справился с задачей. Поддержи меня одним коротким предложением.','Как честно выбрать следующую книгу?']
with open(out,'w') as stream:
 for name in models:
  for i,q in enumerate(queries,1):
   with tempfile.TemporaryFile() as output,tempfile.TemporaryFile() as err:
    p=subprocess.Popen([exe,str(pathlib.Path(folder)/name),q],stdout=output,stderr=err);start=time.monotonic();timed=False
    while True:
     pid,status,rusage=os.wait4(p.pid,os.WNOHANG)
     if pid:break
     if time.monotonic()-start>120:p.kill();pid,status,rusage=os.wait4(p.pid,0);timed=True;break
     time.sleep(.15)
    p.returncode=os.waitstatus_to_exitcode(status);output.seek(0);err.seek(0)
    lines=err.read().decode('utf-8','replace').splitlines();st=next((x for x in lines if x.startswith('load=')),'');raw=output.read().decode('utf-8','replace').strip()
    row={'model':name,'prompt':i,'question':q,'output':raw,'finish':p.returncode,'outer_timeout':timed,'stats':st,'max_rss_kib':rusage.ru_maxrss,'elapsed_s':round(time.monotonic()-start,3)}
    stream.write(json.dumps(row,ensure_ascii=False)+'\n');stream.flush()
