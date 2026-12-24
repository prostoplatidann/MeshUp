// MeshUp Frog Intelligence: no network, plugins, tools, file chooser, or log of prompts.
// Only the manager may supply an installed, hash-verified GGUF in noBackupFilesDir.
#include "llama.h"
#include <algorithm>
#include <atomic>
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <exception>
#include <memory>
#include <mutex>
#include <string>
#include <thread>
#include <vector>
#ifdef __ANDROID__
#include <jni.h>
#endif

namespace frog {
std::atomic<unsigned long long> generation{0};
using clock=std::chrono::steady_clock;
struct Call{unsigned long long ticket;clock::time_point deadline;};
bool stopped(void* p){const auto& c=*static_cast<Call*>(p);return generation.load()!=c.ticket||clock::now()>c.deadline;}
bool loading(float,void* p){return !stopped(p);}
struct Stats{double load=0,ttft=0,speed=0;int tokens=0;};
void silent(enum ggml_log_level,const char*,void*){}
std::string run(const std::string&file,std::string q,Stats& stats,unsigned long long ticket,bool constrained=true){
  static std::mutex gate;std::unique_lock<std::mutex> only(gate,std::try_to_lock);
  if(!only.owns_lock()||q.empty()||q.size()>1600||ticket!=generation.load())return {};
  // Never interpolate chat tokens from the user; no system events, names,
  // session, grade values, contacts or identity are serialized for the model.
  for(char& c:q)if(c=='<'||c=='>'||static_cast<unsigned char>(c)<32)c=' ';
  const std::string prompt="<|im_start|>system\nТы дружелюбная любознательная лягушка. Ответь по-русски кратко, без обид, выдуманных дат и ссылок. Формат JSON: {\"line\":\"короткий полезный ответ\",\"emotion\":\"kind\",\"action\":\"nod\"}. Допустимые эмоции calm, joyful, curious, kind; действия nod, look, hop, rest. Не выдумывай информацию об ученике.<|im_end|>\n<|im_start|>user\n"+q+" /no_think<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n";
  const auto start=clock::now();Call call{ticket,start+std::chrono::seconds(70)};
  static std::once_flag once;std::call_once(once,[]{llama_log_set(silent,nullptr);llama_backend_init();});
  auto m=llama_model_default_params();m.n_gpu_layers=0;m.use_mmap=true;m.use_mlock=false;m.progress_callback=loading;m.progress_callback_user_data=&call;
  using M=std::unique_ptr<llama_model,decltype(&llama_model_free)>; M model(llama_model_load_from_file(file.c_str(),m),llama_model_free);
  if(!model||stopped(&call))return {};
  stats.load=std::chrono::duration<double>(clock::now()-start).count();
  auto* vocab=llama_model_get_vocab(model.get());std::vector<llama_token> ids(720);
  const int count=llama_tokenize(vocab,prompt.c_str(),prompt.size(),ids.data(),ids.size(),true,true);
  if(count<=0||count>700)return {};
  auto c=llama_context_default_params();c.n_ctx=896;c.n_batch=256;c.n_ubatch=128;c.n_threads=std::min(4u,std::max(1u,std::thread::hardware_concurrency()));c.n_threads_batch=c.n_threads;c.abort_callback=stopped;c.abort_callback_data=&call;c.no_perf=true;
  using C=std::unique_ptr<llama_context,decltype(&llama_free)>; C ctx(llama_init_from_model(model.get(),c),llama_free);
  if(!ctx||stopped(&call))return {};
  auto opts=llama_sampler_chain_default_params(); opts.no_perf=true;
  using S=std::unique_ptr<llama_sampler,decltype(&llama_sampler_free)>;S sampler(llama_sampler_chain_init(opts),llama_sampler_free);if(!sampler)return {};
  const auto grammar=R"GB(root ::= "{" ws "\"line\"" ws ":" ws "\"" char+ "\"" ws "," ws "\"emotion\"" ws ":" ws "\"" ("calm" | "joyful" | "curious" | "kind") "\"" ws "," ws "\"action\"" ws ":" ws "\"" ("nod" | "look" | "hop" | "rest") "\"" ws "}"
char ::= [^"\\\x00-\x1f<>]
ws ::= [ \t\n]*
)GB";
  if(constrained){auto* g=llama_sampler_init_grammar(vocab,grammar,"root");if(!g)return {};llama_sampler_chain_add(sampler.get(),g);}
  llama_sampler_chain_add(sampler.get(),llama_sampler_init_greedy());
  for(int off=0;off<count;off+=128){auto batch=llama_batch_get_one(ids.data()+off,std::min(128,count-off));if(stopped(&call)||llama_decode(ctx.get(),batch))return {};}
  auto first=start;std::string text;
  for(int k=0;k<132&&!stopped(&call);++k){
    auto token=llama_sampler_sample(sampler.get(),ctx.get(),-1);
    if(llama_vocab_is_eog(vocab,token))break;
    char buf[192];int n=llama_token_to_piece(vocab,token,buf,sizeof(buf),0,false);
    if(n<0||text.size()+n>1500)return {};
    text.append(buf,n);if(k==0){first=clock::now();stats.ttft=std::chrono::duration<double>(first-start).count();}
    ++stats.tokens;if(text.find('}')!=std::string::npos)break;
    auto b=llama_batch_get_one(&token,1);if(llama_decode(ctx.get(),b))return {};
  }
  stats.speed=(std::max(0,stats.tokens-1))/std::max(.0001,std::chrono::duration<double>(clock::now()-first).count());
  return stopped(&call)?std::string{}:text;
}
}
#ifdef __ANDROID__
extern "C" JNIEXPORT jlong JNICALL Java_ru_meshup_meshup_1app_FrogNative_ticket(JNIEnv*,jclass){return frog::generation.load();}
extern "C" JNIEXPORT void JNICALL Java_ru_meshup_meshup_1app_FrogNative_cancel(JNIEnv*,jclass){++frog::generation;}
extern "C" JNIEXPORT jbyteArray JNICALL Java_ru_meshup_meshup_1app_FrogNative_answer(JNIEnv* env,jclass,jstring path,jbyteArray input,jlong token){
 if(!path||!input)return nullptr;try{
 const int n=env->GetArrayLength(input);if(n<1||n>1600)return nullptr;std::string prompt(n,' ');
 env->GetByteArrayRegion(input,0,n,reinterpret_cast<jbyte*>(prompt.data()));
 const char* p=env->GetStringUTFChars(path,nullptr);if(!p)return nullptr;std::string file(p);env->ReleaseStringUTFChars(path,p);
 frog::Stats st;const auto s=frog::run(file,prompt,st,static_cast<unsigned long long>(token));if(s.empty())return nullptr;
 auto ret=env->NewByteArray(s.size());if(ret)env->SetByteArrayRegion(ret,0,s.size(),reinterpret_cast<const jbyte*>(s.data()));return ret;
 }catch(...){return nullptr;}
}
#else
int main(int argc,char** argv){if(argc<3)return 2;try{frog::Stats st;const auto out=frog::run(argv[1],argv[2],st,0,argc<4||std::string(argv[3])!="raw");std::printf("%s\n",out.c_str());std::fprintf(stderr,"load=%.3f ttft=%.3f generation_tps=%.2f tokens=%d\n",st.load,st.ttft,st.speed,st.tokens);return out.empty()?1:0;}catch(...){return 1;}}
#endif
