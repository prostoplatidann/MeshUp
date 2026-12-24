// MeshUp Frog: one bounded isolated read-only model session. No network, tools,
// system events, prompts in logs, or reused conversation/KV state.
#include "llama.h"
#include <algorithm>
#include <array>
#include <atomic>
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <exception>
#include <memory>
#include <mutex>
#include <string>
#include <thread>
#include <vector>
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>
#ifdef __ANDROID__
#include <jni.h>
#endif

namespace frog {
using Clock=std::chrono::steady_clock;
enum Phase { IDLE, LOAD, CONTEXT, PREFILL, GENERATE, COMPLETE };
enum Code { RUNNING, OK, CANCELLED, BUSY, LOAD_FAILED, LOAD_TIMEOUT, CONTEXT_FAILED, CONTEXT_TIMEOUT,
    PREFILL_FAILED, PREFILL_TIMEOUT, GENERATION_FAILED, GENERATION_TIMEOUT, INVALID_OUTPUT, PROMPT_TOO_LONG,
    INTERNAL_ERROR, INVALID_REQUEST, ENGINE_UNAVAILABLE, TEMPLATE_INVALID };
std::atomic<unsigned long long> generation{0};
// Index contract mirrored by FrogWire. Only non-sensitive counters, no prompt/path.
std::array<std::atomic<long long>,10> status{};
std::mutex gate;
using Model=std::unique_ptr<llama_model,decltype(&llama_model_free)>;
using Context=std::unique_ptr<llama_context,decltype(&llama_free)>;
using Sampler=std::unique_ptr<llama_sampler,decltype(&llama_sampler_free)>;
struct Cached {Model model{nullptr,llama_model_free}; struct stat inode{}; long long key=0; int kind=-1;};
Cached resident;
void reset_model(){resident.model.reset();resident.key=0;resident.kind=-1;resident.inode={};}
long long millis(Clock::time_point from){return std::chrono::duration_cast<std::chrono::milliseconds>(Clock::now()-from).count();}
long long timestamp(){return std::chrono::duration_cast<std::chrono::milliseconds>(Clock::now().time_since_epoch()).count();}
struct Call {unsigned long long ticket; std::atomic<long long> end{0}; Phase phase=IDLE;};
bool cancelled(const Call& c){return generation.load()!=c.ticket;}
bool stopped(void* p){const auto& c=*static_cast<Call*>(p);return cancelled(c)||timestamp()>c.end.load();}
void phase(Call& c,Phase p,int seconds,int pct=-1){c.phase=p;c.end.store(timestamp()+seconds*1000LL);status[3].store(pct);status[1].store(p);}
Code failure(const Call& c,Code other){
    if(cancelled(c))return CANCELLED;
    if(timestamp()>c.end.load())switch(c.phase){case LOAD:return LOAD_TIMEOUT;case CONTEXT:return CONTEXT_TIMEOUT;case PREFILL:return PREFILL_TIMEOUT;case GENERATE:return GENERATION_TIMEOUT;default:return other;}
    return other;
}
bool loading(float p,void* arg){status[3].store(static_cast<int>(std::clamp(p,0.f,1.f)*100));return !stopped(arg);}
void silent(enum ggml_log_level,const char*,void*){}
void init_status(unsigned long long token){status[0].store(0);for(size_t i=1;i<status.size();i++)status[i].store(0);status[3].store(-1);status[0].store(static_cast<long long>(token));}
std::array<long long,10> snapshot(){std::array<long long,10> a{};for(size_t i=0;i<a.size();i++)a[i]=status[i].load();if(a[0]!=status[0].load())a[0]=-1;return a;}
std::string fail(Code c){status[2].store(c);return {};}

bool same_inode(const struct stat& a,const struct stat& b){
    return a.st_dev==b.st_dev&&a.st_ino==b.st_ino&&a.st_size==b.st_size&&a.st_mode==b.st_mode&&a.st_nlink==b.st_nlink&&
        a.st_mtim.tv_sec==b.st_mtim.tv_sec&&a.st_mtim.tv_nsec==b.st_mtim.tv_nsec&&a.st_ctim.tv_sec==b.st_ctim.tv_sec&&a.st_ctim.tv_nsec==b.st_ctim.tv_nsec;
}
bool readonly_regular(int fd,struct stat& s){const int flags=fcntl(fd,F_GETFL);return flags>=0&&(flags&O_ACCMODE)==O_RDONLY&&fstat(fd,&s)==0&&S_ISREG(s.st_mode)&&s.st_size>0;}
bool closed_object(const std::string& out){
    bool in=false,escaped=false;int level=0;bool opened=false;
    for(char c:out){if(in){if(escaped)escaped=false;else if(c=='\\')escaped=true;else if(c=='"')in=false;continue;}if(c=='"'){in=true;continue;}if(c=='{'){++level;opened=true;}else if(c=='}'){if(--level==0)return opened;}}
    return false;
}
std::string run(int fd,std::string q,unsigned long long token,long long key,int threads,int kind,bool constrained=true){
    std::unique_lock<std::mutex> only(gate,std::try_to_lock);
    if(!only.owns_lock()){init_status(token);return fail(BUSY);}
    init_status(token);
    Call call{token};
    if(cancelled(call))return fail(CANCELLED);
    struct stat identity{};
    if(q.empty()||q.size()>1600||key<=0||threads<1||threads>4||kind!=0||!readonly_regular(fd,identity))return fail(INVALID_REQUEST);
    for(char& c:q)if(c=='<'||c=='>'||static_cast<unsigned char>(c)<32)c=' ';
    // Gemma 3 IT has no system role. Its official template folds system text
    // into the first user turn. add_special=true below contributes the single BOS.
    const std::string instruction=constrained?"Ты дружелюбная лягушка. Ответь по-русски одной-двумя короткими фразами. Не выдумывай личные данные, даты или ссылки. JSON: {\"line\":\"ответ\",\"emotion\":\"kind\",\"action\":\"nod\"}.":"Ответь естественно по-русски одной-двумя короткими фразами. Не выдумывай личные данные, даты или ссылки.";
    const std::string prompt="<start_of_turn>user\n"+instruction+"\n\n"+q+"<end_of_turn>\n<start_of_turn>model\n";
    // Native loader receives only a capability created from an already-open FD.
    // MESHUP_VERIFIED_MODEL_FD in pinned ggml duplicates it, never reopens a path.
    // Disable direct I/O; no split/model discovery and no user-supplied filename.
    const std::string capability="meshup-verified-fd:"+std::to_string(fd);
    static std::once_flag once;
    std::call_once(once,[]{llama_log_set(silent,nullptr);llama_backend_init();});
    const bool warm=resident.model&&resident.key==key&&resident.kind==kind&&same_inode(identity,resident.inode);
    status[5].store(warm?1:0);
    phase(call,LOAD,kind==0?28:48,0);
    auto load_start=Clock::now();
    if(!warm){
        reset_model();
        auto m=llama_model_default_params();m.n_gpu_layers=0;m.use_mmap=true;m.use_mlock=false;m.use_direct_io=false;m.progress_callback=loading;m.progress_callback_user_data=&call;
        Model candidate(llama_model_load_from_file(capability.c_str(),m),llama_model_free);
        // For the 0.6B budget only, try descriptor reads if the OS does not allow
        // mmap on a transferred FD. Both attempts share the SAME phase deadline.
        if(!candidate&&!stopped(&call)&&kind==0){m.use_mmap=false;status[3].store(0);candidate.reset(llama_model_load_from_file(capability.c_str(),m));}
        status[6].store(millis(load_start));
        if(!candidate||stopped(&call))return fail(failure(call,LOAD_FAILED));
        resident.model=std::move(candidate);resident.key=key;resident.kind=kind;resident.inode=identity;
    }
    auto* model=resident.model.get();auto* vocab=llama_model_get_vocab(model);std::vector<llama_token> ids(720);
    const int count=llama_tokenize(vocab,prompt.c_str(),prompt.size(),ids.data(),ids.size(),true,true);
    constexpr int context_size=512;constexpr int limit=96;
    if(count<=0||count+limit+2>context_size)return fail(PROMPT_TOO_LONG);
    // Do not guess chat tokens of a different/incompatible GGUF. Exact Gemma
    // catalog is expected to tokenize one BOS and an EOG end_of_turn token.
    llama_token eot[4];const char* stop="<end_of_turn>";
    const int eot_count=llama_tokenize(vocab,stop,std::strlen(stop),eot,4,false,true);
    const auto bos=llama_vocab_bos(vocab);
    if(bos<0||ids[0]!=bos||std::count(ids.begin(),ids.begin()+count,bos)!=1||eot_count!=1||!llama_vocab_is_eog(vocab,eot[0]))return fail(TEMPLATE_INVALID);
    // Reuse model weights, NOT the context: no previous prompts/KV/logits are used.
    // A small context is enough for the explicit bounded message.
    phase(call,CONTEXT,10);auto context_start=Clock::now();
    auto c=llama_context_default_params();c.n_ctx=context_size;c.n_batch=128;c.n_ubatch=64;c.n_threads=threads;c.n_threads_batch=threads;c.abort_callback=stopped;c.abort_callback_data=&call;c.no_perf=true;
    Context ctx(llama_init_from_model(model,c),llama_free);status[9].store(millis(context_start));
    if(!ctx||stopped(&call))return fail(failure(call,CONTEXT_FAILED));
    auto opts=llama_sampler_chain_default_params();opts.no_perf=true;
    Sampler sampler(llama_sampler_chain_init(opts),llama_sampler_free);if(!sampler)return fail(INTERNAL_ERROR);
    const auto grammar=R"GB(root ::= "{" ws "\"line\"" ws ":" ws "\"" char+ "\"" ws "," ws "\"emotion\"" ws ":" ws "\"" ("calm" | "joyful" | "curious" | "kind") "\"" ws "," ws "\"action\"" ws ":" ws "\"" ("nod" | "look" | "hop" | "rest") "\"" ws "}"
char ::= [^"\\\x00-\x1f<>]
ws ::= [ ]?
)GB";
    if(constrained){auto* g=llama_sampler_init_grammar(vocab,grammar,"root");if(!g)return fail(INTERNAL_ERROR);llama_sampler_chain_add(sampler.get(),g);}
    llama_sampler_chain_add(sampler.get(),llama_sampler_init_greedy());
    phase(call,PREFILL,23,0);auto prefill_start=Clock::now();
    for(int off=0;off<count;off+=64){int n=std::min(64,count-off);auto batch=llama_batch_get_one(ids.data()+off,n);if(stopped(&call)||llama_decode(ctx.get(),batch))return fail(failure(call,PREFILL_FAILED));status[3].store((off+n)*100/count);}
    status[7].store(millis(prefill_start));
    if(stopped(&call))return fail(failure(call,PREFILL_FAILED));
    phase(call,GENERATE,kind==0?43:58);const auto gen_start=Clock::now();std::string text;bool complete=false;
    for(int k=0;k<limit&&!stopped(&call);++k){
        auto t=llama_sampler_sample(sampler.get(),ctx.get(),-1);
        if(llama_vocab_is_eog(vocab,t)){complete=!constrained&&!text.empty();break;}
        char buf[192];int n=llama_token_to_piece(vocab,t,buf,sizeof(buf),0,false);
        if(n<0||text.size()+n>1500){status[8].store(millis(gen_start));return fail(INVALID_OUTPUT);}
        text.append(buf,n);status[4].store(k+1);
        if(constrained&&closed_object(text)){complete=true;break;}
        auto batch=llama_batch_get_one(&t,1);if(llama_decode(ctx.get(),batch)){status[8].store(millis(gen_start));return fail(failure(call,GENERATION_FAILED));}
    }
    status[8].store(millis(gen_start));
    if(cancelled(call))return fail(CANCELLED);
    if(!complete){
        const Code code=stopped(&call)?failure(call,GENERATION_FAILED):INVALID_OUTPUT;
#ifndef __ANDROID__
        // Diagnostic raw mode keeps truncated synthetic responses for honest host evaluation only.
        if(!constrained){status[2].store(code);return text;}
#endif
        return fail(code);
    }
    // Complete response before cancellation wins over a deadline at the final
    // sampling boundary. Main-process ticket/owner/FD checks still apply.
    status[1].store(COMPLETE);status[2].store(OK);return text;
}
void release(){std::lock_guard<std::mutex> lk(gate);reset_model();}
}
#ifdef __ANDROID__
extern "C" JNIEXPORT jlong JNICALL Java_ru_meshup_meshup_1app_FrogNative_ticket(JNIEnv*,jclass){return ++frog::generation;}
extern "C" JNIEXPORT void JNICALL Java_ru_meshup_meshup_1app_FrogNative_cancel(JNIEnv*,jclass){++frog::generation;}
extern "C" JNIEXPORT void JNICALL Java_ru_meshup_meshup_1app_FrogNative_release(JNIEnv*,jclass){frog::release();}
extern "C" JNIEXPORT jlongArray JNICALL Java_ru_meshup_meshup_1app_FrogNative_status(JNIEnv* env,jclass){
    const auto a=frog::snapshot();jlong arr[10];for(size_t i=0;i<a.size();++i)arr[i]=a[i];auto r=env->NewLongArray(10);if(r)env->SetLongArrayRegion(r,0,10,arr);return r;
}
extern "C" JNIEXPORT jbyteArray JNICALL Java_ru_meshup_meshup_1app_FrogNative_answer(JNIEnv* env,jclass,jint fd,jbyteArray input,jlong token,jlong key,jint threads,jint kind){
    if(!input)return nullptr;try{
        const int n=env->GetArrayLength(input);if(n<1||n>1600){frog::init_status(token);frog::fail(frog::INVALID_REQUEST);return nullptr;}
        std::string prompt(n,' ');env->GetByteArrayRegion(input,0,n,reinterpret_cast<jbyte*>(prompt.data()));if(env->ExceptionCheck())return nullptr;
        const auto text=frog::run(fd,std::move(prompt),static_cast<unsigned long long>(token),key,threads,kind);
        if(text.empty())return nullptr;auto ret=env->NewByteArray(text.size());if(ret)env->SetByteArrayRegion(ret,0,text.size(),reinterpret_cast<const jbyte*>(text.data()));return ret;
    }catch(...){frog::fail(frog::INTERNAL_ERROR);return nullptr;}
}
#else
// Same production path in local host tests. --fd uses a descriptor inherited
// from the launcher; ordinary CLI opens only model once, then capability loader.
int main(int argc,char** argv){
    if(argc<3)return 2;try{
        bool inherited=std::string(argv[1])=="--fd";int i=inherited?3:2;if(argc<=i)return 2;
        int fd=inherited?std::stoi(argv[2]):open(argv[1],O_RDONLY|O_CLOEXEC|O_NOFOLLOW);if(fd<0)return 3;
        std::string q=argv[i++];bool grammar=true;if(i<argc&&std::string(argv[i])=="raw"){grammar=false;++i;}
        int threads=i<argc?std::stoi(argv[i++]):2;int repeats=i<argc?std::stoi(argv[i++]):1;int cancel_ms=i<argc?std::stoi(argv[i++]):0;std::string second=i<argc?argv[i]:q;
        int failures=0;for(int n=0;n<repeats;n++){
            auto ticket=++frog::generation;std::atomic<bool> done{false};std::thread killer;
            if(n==0&&cancel_ms>0)killer=std::thread([&]{std::this_thread::sleep_for(std::chrono::milliseconds(cancel_ms));if(!done.load())++frog::generation;});
            auto answer=frog::run(fd,n%2?second:q,ticket,42,threads,0,grammar);done.store(true);if(killer.joinable())killer.join();
            const auto s=frog::snapshot();std::printf("%s\n",answer.c_str());std::fprintf(stderr,"phase=%lld code=%lld warm=%lld load_ms=%lld context_ms=%lld prefill_ms=%lld generate_ms=%lld tokens=%lld\n",s[1],s[2],s[5],s[6],s[9],s[7],s[8],s[4]);
            if(s[2]!=frog::OK&&!(n==0&&cancel_ms>0&&s[2]==frog::CANCELLED))++failures;
            if(n==0&&cancel_ms>0)frog::release();
        }
        frog::release();if(!inherited)close(fd);return failures?1:0;
    }catch(...){frog::release();return 1;}
}
#endif
