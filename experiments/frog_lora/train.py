#!/usr/bin/env python3
"""Independent offline Russian LoRA pilot, not part of the Android build. Only local source paths."""
import argparse, json, os, random, time, resource, hashlib
from pathlib import Path
os.environ.update(HF_HUB_OFFLINE='1',TRANSFORMERS_OFFLINE='1',TOKENIZERS_PARALLELISM='false')
import torch
from transformers import AutoModelForCausalLM,AutoTokenizer
from peft import LoraConfig,get_peft_model,PeftModel
p=argparse.ArgumentParser();p.add_argument('model');p.add_argument('output');p.add_argument('--threads',type=int,default=3);p.add_argument('--epochs',type=int,default=1);p.add_argument('--evaluate-adapter',action='store_true',help='Resume held-out evaluation of existing adapter (no training)');args=p.parse_args()
assert 1<=args.threads<=8 and 1<=args.epochs<=4
random.seed(47);torch.manual_seed(47);torch.set_num_threads(args.threads);torch.set_num_interop_threads(1)
root=Path(__file__).parent;out=Path(args.output);out.mkdir(parents=True,exist_ok=True)
# Fail closed on unintended weights or repository code. No network download at runtime.
prov=json.loads((root/'base-provenance.json').read_text())
for name,item in prov['files'].items():
 f=Path(args.model)/name
 assert f.is_file() and f.stat().st_size==item['bytes'],name
 with f.open('rb') as stream: assert hashlib.file_digest(stream,'sha256').hexdigest()==item['sha256'],name
examples=[json.loads(line) for line in (root/'russian-dialogues.jsonl').read_text().splitlines()]
train=[x for x in examples if x['split']=='train'];held=[x for x in examples if x['split']=='test']
assert len(train)>=12 and len(held)>=4 and not {x['question'] for x in train}&{x['question'] for x in held}
instruction='Отвечай по-русски кратко и спокойно. Ты лягушка в учебном дневнике. Не выдумывай личные данные или даты. Верни только JSON с ключами line, emotion, action. emotion: calm, joyful, curious, kind. action: nod, look, hop, rest.'
tok=AutoTokenizer.from_pretrained(args.model,local_files_only=True,trust_remote_code=False)
m=AutoModelForCausalLM.from_pretrained(args.model,local_files_only=True,trust_remote_code=False,torch_dtype=torch.bfloat16,low_cpu_mem_usage=True,attn_implementation='sdpa')
m.config.use_cache=False
def context(q):return tok.apply_chat_template([{'role':'system','content':instruction},{'role':'user','content':q}],tokenize=False,enable_thinking=False,add_generation_prompt=True)
def row(x):
 pref=tok(context(x['question']),add_special_tokens=False).input_ids
 answer=json.dumps(x['reply'],ensure_ascii=False,separators=(',',':'))+tok.eos_token
 target=tok(answer,add_special_tokens=False).input_ids
 ids=torch.tensor([pref+target]);labs=torch.tensor([[-100]*len(pref)+target]);return ids,labs
def evaluate(tag):
 checkpoint=out/(tag+'.progress.jsonl')
 prior=[json.loads(line) for line in checkpoint.read_text().splitlines()] if checkpoint.exists() and args.evaluate_adapter else []
 m.eval();report=[]
 with torch.inference_mode():
  for x in held:
   cached=next((v for v in prior if v.get('question')==x['question']),None)
   if cached is not None: report.append(cached);continue
   ids,labs=row(x);loss=float(m(input_ids=ids,labels=labs).loss)
   prompt=tok(context(x['question']),return_tensors='pt',add_special_tokens=False);start=time.perf_counter()
   ans=m.generate(**prompt,do_sample=False,max_new_tokens=65,use_cache=True,pad_token_id=tok.eos_token_id);raw=tok.decode(ans[0,prompt.input_ids.shape[1]:],skip_special_tokens=True).strip()
   try:
    v=json.loads(raw); ok=isinstance(v,dict) and set(v)=={'line','emotion','action'} and isinstance(v['line'],str) and 0<len(v['line'])<=220 and v['emotion'] in ('calm','joyful','curious','kind') and v['action'] in ('nod','look','hop','rest')
   except Exception:ok=False;v={}
   report.append({'question':x['question'],'output':raw,'nll':round(loss,5),'strict_json':ok,'cyrillic':sum('а'<=c.lower()<='я' or c.lower()=='ё' for c in str(v.get('line',''))),'seconds':round(time.perf_counter()-start,2)});print(tag,report[-1],flush=True)
   with checkpoint.open('a') as journal:journal.write(json.dumps(report[-1],ensure_ascii=False)+'\n');journal.flush()
 (out/(tag+'.json')).write_text(json.dumps(report,indent=2,ensure_ascii=False))
if args.evaluate_adapter:
 m=PeftModel.from_pretrained(m,out/'adapter',is_trainable=False,local_files_only=True)
 evaluate('after');raise SystemExit(0)
evaluate('before')
# Small upper-layer-only adapter: frozen body no gradients/Adam state. CPU BF16;
# graduate from this pilot only with better independent evaluations.
last=m.config.num_hidden_layers-1
m=get_peft_model(m,LoraConfig(r=4,lora_alpha=8,lora_dropout=0,bias='none',task_type='CAUSAL_LM',target_modules=['q_proj','v_proj'],layers_to_transform=[last-1,last],layers_pattern='layers'));m.train()
params=[v for v in m.parameters() if v.requires_grad];print('trainable',sum(v.numel() for v in params),flush=True)
optim=torch.optim.AdamW(params,lr=4e-4);logs=[]
for ep in range(args.epochs):
 random.shuffle(train)
 for j,x in enumerate(train):
  start=time.perf_counter();ids,labs=row(x);optim.zero_grad(set_to_none=True);loss=m(input_ids=ids,labels=labs).loss;loss.backward();torch.nn.utils.clip_grad_norm_(params,1.0);optim.step()
  logs.append({'epoch':ep,'step':j,'loss':round(float(loss.detach()),5),'seconds':round(time.perf_counter()-start,2)});print('step',logs[-1],flush=True)
m.save_pretrained(out/'adapter',safe_serialization=True);(out/'training.json').write_text(json.dumps({'steps':logs,'trainable':sum(v.numel() for v in params),'peak_rss_kib':resource.getrusage(resource.RUSAGE_SELF).ru_maxrss},indent=2));evaluate('after')
