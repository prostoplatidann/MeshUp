package ru.meshup.meshup_app

import android.app.ActivityManager
import android.app.Service
import android.content.*
import android.os.*
import android.system.ErrnoException
import android.system.Os
import android.system.OsConstants
import android.system.StructStat
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest
import java.util.concurrent.Executors

/** Dedicated isolated UID. A verified, read-only descriptor is the only handle
 * the worker receives. No profile identity, history, account data or path from Dart.
 * Only model weights may stay resident; each request creates and frees its context. */
internal class FrogNative {
    companion object {
        init { System.loadLibrary("meshup_frog") }
        @JvmStatic external fun ticket(): Long
        @JvmStatic external fun cancel()
        @JvmStatic external fun release()
        @JvmStatic external fun status(): LongArray
        @JvmStatic external fun answer(modelFd:Int,input:ByteArray,ticket:Long,modelKey:Long,threads:Int,modelClass:Int):ByteArray?
    }
}

private object FrogWire {
    const val RUN=1; const val CANCEL=2; const val PROGRESS=3; const val RESULT=4
    val phases=listOf("idle","load","context","prefill","generate","complete")
    val codes=listOf("running","ok","cancelled","busy","load_failed","load_timeout","context_failed","context_timeout",
        "prefill_failed","prefill_timeout","generation_failed","generation_timeout","invalid_output","prompt_too_long","internal_error","invalid_request","engine_unavailable","template_invalid")
    val failures=codes.toSet()+setOf("unsupported","low_memory","unauthorized","file_missing","file_invalid","file_changed","verify_timeout","bind_failed","bind_timeout","service_lost")
    fun phase(a:LongArray?):String=phases.getOrNull(a?.getOrNull(1)?.toInt()?:0)?:"idle"
    fun code(a:LongArray?):String=codes.getOrNull(a?.getOrNull(2)?.toInt()?:16)?:"internal_error"
    fun data(req:Long, a:LongArray?, overrideCode:String?=null, answer:ByteArray?=null):Bundle=Bundle().apply {
        putLong("request",req);putString("phase",phase(a));putString("code",overrideCode?:code(a))
        val pct=a?.getOrNull(3)?.toInt()?:-1;if(pct in 0..100)putInt("percent",pct)
        putInt("tokens",(a?.getOrNull(4)?:0).coerceIn(0,200).toInt());putBoolean("warm",a?.getOrNull(5)==1L)
        for((i,k) in listOf(6 to "loadMs",7 to "prefillMs",8 to "generateMs",9 to "contextMs"))putLong(k,(a?.getOrNull(i)?:0).coerceIn(0,240000))
        if(answer!=null&&answer.size in 1..1500&&(overrideCode?:code(a))=="ok")putByteArray("answer",answer)
    }
}

class FrogInferenceService:Service() {
    private val worker=Executors.newSingleThreadExecutor()
    private val ui=Handler(Looper.getMainLooper())
    @Volatile private var dead=false
    private var allowedUid=-1
    private var isolatedConfirmed=false
    private data class Work(val request:Long,val nativeTicket:Long,val reply:Messenger)
    private var active:Work?=null
    private fun send(reply:Messenger,kind:Int,data:Bundle) {runCatching{reply.send(Message.obtain(null,kind).apply{this.data=data})}}
    private fun poll(a:Work) {
        if(dead||active!==a)return
        val st=runCatching{FrogNative.status()}.getOrNull()
        if(st?.getOrNull(0)==a.nativeTicket)send(a.reply,FrogWire.PROGRESS,FrogWire.data(a.request,st))
        ui.postDelayed({poll(a)},300)
    }
    private val messenger by lazy {Messenger(Handler(Looper.getMainLooper()){m ->
        if(m.sendingUid!=allowedUid){
            // Reject other callers without starting native work; close an unexpected transferred FD.
            if(m.what==FrogWire.RUN)runCatching{@Suppress("DEPRECATION") val fd=m.data.getParcelable<ParcelFileDescriptor>("model");fd?.close()}
            return@Handler true
        }
        if(m.what==FrogWire.CANCEL){runCatching{FrogNative.cancel()};return@Handler true}
        if(m.what!=FrogWire.RUN||dead)return@Handler true
        val reply=m.replyTo?:return@Handler true
        val request=m.data.getLong("request",-1)
        @Suppress("DEPRECATION") val model=m.data.getParcelable<ParcelFileDescriptor>("model")
        val prompt=m.data.getByteArray("input");val key=m.data.getLong("modelKey",0)
        val threads=m.data.getInt("threads",0);val modelClass=m.data.getInt("modelClass",-1)
        fun reject(code:String){runCatching{model?.close()};prompt?.fill(0);send(reply,FrogWire.RESULT,FrogWire.data(request,null,code))}
        if(!isolatedConfirmed){reject("engine_unavailable");return@Handler true}
        if(model==null||prompt==null||prompt.size !in 1..1600||request<=0||key<=0||threads !in 1..4||modelClass !in 0..2){reject("invalid_request");return@Handler true}
        if(active!=null){reject("busy");return@Handler true}
        val token=runCatching{FrogNative.ticket()}.getOrNull()
        if(token==null){reject("engine_unavailable");return@Handler true}
        val work=Work(request,token,reply);active=work
        worker.execute {
            var answer:ByteArray?=null;var fault:String?=null
            try {model.use{if(!dead)answer=FrogNative.answer(it.fd,prompt,token,key,threads,modelClass)else fault="cancelled"}}
            catch(_:OutOfMemoryError){fault="low_memory"}
            catch(_:LinkageError){fault="engine_unavailable"}
            catch(_:Exception){fault="internal_error"}
            finally {prompt.fill(0)}
            val st=runCatching{FrogNative.status()}.getOrNull()
            if(fault==null&&(st?.getOrNull(0)!=token||FrogWire.code(st)=="running"))fault="internal_error"
            if(fault==null&&FrogWire.code(st)=="ok"&&(answer==null||answer!!.size !in 1..1500))fault="invalid_output"
            val packet=FrogWire.data(request,st,fault,answer)
            ui.post {if(active===work){active=null;if(!dead)send(reply,FrogWire.RESULT,packet)}}
        };poll(work);true
    })}
    override fun onBind(intent:Intent):IBinder {
        allowedUid=intent.getIntExtra("clientUid",-1)
        // Manifest fixes this service as isolated/non-exported. Also fail closed
        // at runtime: pre-28 Android has no public Process.isIsolated().
        isolatedConfirmed=allowedUid>0&&allowedUid!=Process.myUid()&&(Build.VERSION.SDK_INT<28||Process.isIsolated())
        return messenger.binder
    }
    override fun onDestroy(){
        dead=true;active=null;runCatching{FrogNative.cancel()}
        runCatching{worker.execute {runCatching{FrogNative.release()}}};worker.shutdown()
        // Last resort for an uninterruptible native/disk operation. The manifest
        // and UID check above guarantee this is NOT the application UI process.
        if(isolatedConfirmed)ui.postDelayed({if(!worker.isTerminated)Process.killProcess(Process.myPid())},4000)
        super.onDestroy()
    }
}

/** Main UI only handles explicit bounded requests. Never accept a file path
 * from Dart; verify the descriptor actually sent and recheck identity on reuse. */
internal class FrogModels(private val app:MainActivity,private val owns:(String)->Boolean){
    private val root get()=File(app.noBackupFilesDir,"frog_models_v1")
    private val memoryRoot get()=File(app.noBackupFilesDir,"frog_preferences_v1")
    private val ui=Handler(Looper.getMainLooper())
    private val disk=Executors.newSingleThreadExecutor()
    private val hashing=Executors.newSingleThreadExecutor()
    // Exact Gemma 3 1B Instruct GGUF content digest, immutable registry blob.
    private val specs=mapOf("gemma1b" to Spec(806058400,1750,"2f8c3d137f2496dcb4019e17a50f2974b89c1be1a742db3c80cc86f91cafeeef",0))
    // Replaced with the exact terms receipt fingerprint when the pinned catalog is finalized.
    private val gemmaTermsSha="62ecf72b0b40271d6ef66d49368be0cfafe66ecb3b98a39ef0e9746af5983ba3"
    private val gemmaProhibitedSha="d3ef3b21a7c5c291b15fcdbc1de75505d2e98ffd8b6f7fe191fcb0a9de4c4dfc"
    data class Spec(val bytes:Long,val ram:Int,val sha:String,val modelClass:Int)
    private fun stamp(s:StructStat)=FrogRuntimePolicy.FileStamp(s.st_dev,s.st_ino,s.st_size,s.st_mode,s.st_uid,s.st_nlink,
        s.st_mtime,if(Build.VERSION.SDK_INT>=27)s.st_mtim.tv_nsec else -1,
        s.st_ctime,if(Build.VERSION.SDK_INT>=27)s.st_ctim.tv_nsec else -1)
    private data class Verified(val file:File,val fd:ParcelFileDescriptor,val stamp:FrogRuntimePolicy.FileStamp)
    private class Warm(val owner:String,val id:String,val verified:Verified,val key:Long){
        var connection:ServiceConnection?=null;var remote:Messenger?=null;var bound=false
    }
    private class Job(val serial:Long,val owner:String,val id:String,val spec:Spec,val input:ByteArray,val result:MethodChannel.Result){
        val clock=FrogRuntimePolicy.PhaseClock(spec.modelClass,SystemClock.elapsedRealtime());val phase get()=clock.phase
        var percent:Int?=null;var tokens=0;var warm=false
    }
    private var session:Warm?=null
    private var pending:Job?=null
    private var nextSerial=0L
    private var idleLease=0L
    @Volatile private var liveSerial=0L
    @Volatile private var epoch=0L
    private var closed=false
    private var demoTermsAccepted=false
    private val revokedTerms=mutableSetOf<String>()
    private val mem get()=ActivityManager.MemoryInfo().also {(app.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager).getMemoryInfo(it)}
    private val supported get()=Process.is64Bit()&&Build.SUPPORTED_64_BIT_ABIS.any{it=="arm64-v8a"||it=="x86_64"}
    private val reusable get()=FrogRuntimePolicy.reusable(Build.VERSION.SDK_INT) // precise inode-change timestamps; older Android reverifies instead
    private fun enough(s:Spec,warm:Boolean=false):Boolean{val m=mem;return FrogRuntimePolicy.enough(supported,m.lowMemory,m.availMem,m.threshold,s.ram,warm)}
    private fun validOwner(owner:String)=!closed&&!app.isFinishing&&app.hasWindowFocus()&&owns(owner)
    private fun termsFile(owner:String):File? {
        if(owner!="demo"&&!Regex("[0-9a-f]{64}").matches(owner))return null
        if(!Regex("[0-9a-f]{64}").matches(gemmaTermsSha))return null
        val digest=MessageDigest.getInstance("SHA-256").digest(("gemma-terms-v2:"+owner+":"+specs.getValue("gemma1b").sha+":"+gemmaTermsSha+":"+gemmaProhibitedSha).toByteArray(Charsets.UTF_8)).joinToString(""){ "%02x".format(it) }
        return File(File(app.noBackupFilesDir,"frog_gemma_terms_v2"),digest)
    }
    private fun termsAccepted(owner:String):Boolean {
        if(owner=="demo")return demoTermsAccepted // no durable receipt shared between different demo visitors
        if(owner in revokedTerms)return false
        return runCatching {val f=termsFile(owner);f!=null&&f.isFile&&f.length()==gemmaTermsSha.length.toLong()&&f.readText()==gemmaTermsSha}.getOrDefault(false)
    }
    private fun acceptTerms(owner:String,sha:String):Boolean=runCatching {
        if(sha!=gemmaTermsSha||!validOwner(owner)||!supported)return false
        if(owner=="demo"){demoTermsAccepted=true;return true}
        val f=termsFile(owner)?:return false;check(f.parentFile!!.isDirectory||f.parentFile!!.mkdirs())
        val a=android.util.AtomicFile(f);val os=a.startWrite();try{os.write(gemmaTermsSha.toByteArray(Charsets.UTF_8));a.finishWrite(os)}catch(e:Exception){a.failWrite(os);throw e}
        revokedTerms.remove(owner);termsAccepted(owner)
    }.getOrDefault(false)
    private fun valid(j:Job)=FrogRuntimePolicy.current(j.serial,pending?.serial,liveSerial,validOwner(j.owner))
    private fun unchanged(v:Verified):Boolean=runCatching {
        FrogRuntimePolicy.unchanged(v.stamp,stamp(Os.fstat(v.fd.fileDescriptor)),stamp(Os.lstat(v.file.absolutePath)))
    }.getOrDefault(false)
    private fun dropSession(){
        idleLease++;val old=session?:return;session=null
        runCatching{old.remote?.send(Message.obtain(null,FrogWire.CANCEL))}
        if(old.bound){old.bound=false;old.connection?.let{runCatching{app.unbindService(it)}}}
        runCatching{old.verified.fd.close()}
    }
    private fun resultMap(code:String,phase:String,warm:Boolean=false,packet:Bundle?=null): Map<String,Any?> = linkedMapOf(
        "code" to code,"phase" to phase,"warm" to warm,
        "tokens" to (packet?.getInt("tokens",0)?:0).coerceIn(0,200),
        "loadMs" to (packet?.getLong("loadMs",0)?:0).coerceIn(0,240000),
        "contextMs" to (packet?.getLong("contextMs",0)?:0).coerceIn(0,240000),
        "prefillMs" to (packet?.getLong("prefillMs",0)?:0).coerceIn(0,240000),
        "generateMs" to (packet?.getLong("generateMs",0)?:0).coerceIn(0,240000),
        "answer" to if(code=="ok")packet?.getByteArray("answer")?.takeIf{it.size in 1..1500} else null
    )
    private fun finish(j:Job,code:String,packet:Bundle?=null,keep:Boolean=false){
        if(pending!==j)return;pending=null;liveSerial=0;epoch++;j.input.fill(0)
        val s=session
        if(!keep||!reusable||s==null||!validOwner(j.owner)||!unchanged(s.verified))dropSession()
        else {val lease=++idleLease;ui.postDelayed({if(pending==null&&session===s&&idleLease==lease)dropSession()},60000)}
        j.result.success(resultMap(code,if(code=="ok")"complete" else j.phase,packet?.getBoolean("warm",j.warm)?:j.warm,packet))
    }
    fun cancel(){epoch++;pending?.let{finish(it,"cancelled")};dropSession()}
    fun memoryPressure(){epoch++;pending?.let{finish(it,"low_memory")};dropSession()}
    fun close(){cancel();demoTermsAccepted=false;closed=true;hashing.shutdownNow();disk.shutdown()}
    fun forget(owner:String?){
        cancel();demoTermsAccepted=false
        if(owner!=null){revokedTerms.add(owner);termsFile(owner)?.let{runCatching{android.util.AtomicFile(it).delete()}}
            if(Regex("[0-9a-f]{64}").matches(owner))disk.execute{File(memoryRoot,owner).delete()}
        }
    }
    private val allowed=setOf("Наука","Приключения","Поэзия","Программирование","Фантастика","История")
    private fun phase(j:Job,p:String,pct:Int?=null,tokens:Int=0){
        if(pending!==j)return
        j.clock.next(p,SystemClock.elapsedRealtime());if(j.clock.phase!=p)return
        j.percent=pct;j.tokens=tokens.coerceIn(0,200)
    }
    private fun watchdog(j:Job){
        if(pending!==j)return
        if(!valid(j)){finish(j,"cancelled");return}
        if(j.clock.expired(SystemClock.elapsedRealtime())){finish(j,j.clock.failure());return}
        ui.postDelayed({watchdog(j)},350)
    }
    private class VerifyFailure(val code:String):Exception()
    private fun verify(j:Job,file:File):Verified {
        val original=try{Os.open(file.absolutePath,OsConstants.O_RDONLY or OsConstants.O_NOFOLLOW or OsConstants.O_NONBLOCK or (if(Build.VERSION.SDK_INT>=27)OsConstants.O_CLOEXEC else 0),0)}
            catch(e:ErrnoException){throw VerifyFailure(if(e.errno==OsConstants.ENOENT)"file_missing" else "file_invalid")}
        val fd=try{ParcelFileDescriptor.dup(original)}finally{Os.close(original)}
        try {
            val before=Os.fstat(fd.fileDescriptor);val mark=stamp(before)
            if(!OsConstants.S_ISREG(before.st_mode)||before.st_uid!=Process.myUid()||before.st_size!=j.spec.bytes)throw VerifyFailure("file_invalid")
            val entry=Os.lstat(file.absolutePath)
            if(!OsConstants.S_ISREG(entry.st_mode)||stamp(entry)!=mark)throw VerifyFailure("file_changed")
            val hash=MessageDigest.getInstance("SHA-256");val buf=ByteArray(512*1024);var offset=0L;var announced=-1
            while(offset<j.spec.bytes){
                if(liveSerial!=j.serial||Thread.currentThread().isInterrupted)throw VerifyFailure("cancelled")
                val n=Os.pread(fd.fileDescriptor,buf,0,minOf(buf.size.toLong(),j.spec.bytes-offset).toInt(),offset)
                if(n<=0)throw VerifyFailure("file_invalid")
                hash.update(buf,0,n);offset+=n
                val pct=(offset*100/j.spec.bytes).toInt()
                if(pct!=announced){announced=pct;ui.post{if(pending===j&&j.phase=="verify")phase(j,"verify",pct)}}
            }
            if(hash.digest().joinToString(""){ "%02x".format(it) }!=j.spec.sha)throw VerifyFailure("file_invalid")
            val verified=Verified(file,fd,mark)
            if(!unchanged(verified))throw VerifyFailure("file_changed")
            return verified
        }catch(e:Throwable){runCatching{fd.close()};throw e}
    }
    private fun send(j:Job,s:Warm){
        if(!valid(j)||session!==s||!unchanged(s.verified)){finish(j,if(valid(j))"file_changed" else "cancelled");return}
        if(!enough(j.spec,j.warm)){finish(j,"low_memory");return}
        val reply=Messenger(Handler(Looper.getMainLooper()){m->
            if(pending!==j||session!==s||m.data.getLong("request",-1)!=j.serial)return@Handler true
            if(!valid(j)){finish(j,"cancelled");return@Handler true}
            val p=m.data.getString("phase")?:"idle"
            val pct=m.data.getInt("percent",-1).takeIf{it in 0..100}
            if(p in FrogWire.phases&&p!="idle"&&p!="complete")phase(j,p,pct,m.data.getInt("tokens",0))
            j.warm=m.data.getBoolean("warm",j.warm)
            if(m.what==FrogWire.RESULT){
                if(!unchanged(s.verified))finish(j,"file_changed")
                else {
                    var code=m.data.getString("code")?.takeIf{it in FrogWire.failures&&it!="running"}?:"internal_error"
                    if(code=="ok"&&m.data.getByteArray("answer")?.size?.let{it in 1..1500}!=true)code="invalid_output"
                    // A valid model can remain live after a short/incomplete response;
                    // all resource, lifecycle, service and time-limit failures unload it.
                    finish(j,code,m.data,keep=code in setOf("ok","invalid_output","prompt_too_long"))
                }
            };true
        })
        phase(j,"load",0)
        val sent=runCatching {
            val target=s.remote?:throw IllegalStateException();s.verified.fd.let{ fd->
                target.send(Message.obtain(null,FrogWire.RUN).apply{replyTo=reply;data=Bundle().apply{
                    putLong("request",j.serial);putLong("modelKey",s.key);putParcelable("model",fd);putByteArray("input",j.input)
                    putInt("threads",Runtime.getRuntime().availableProcessors().coerceIn(1,2));putInt("modelClass",j.spec.modelClass)
                }})
            }
        }.isSuccess
        j.input.fill(0);if(!sent)finish(j,"service_lost")
    }
    private fun start(j:Job){
        val old=session
        if(reusable&&old!=null&&old.owner==j.owner&&old.id==j.id&&old.remote!=null&&unchanged(old.verified)){
            j.warm=true;send(j,old);return
        }
        dropSession();phase(j,"verify",0)
        val file=File(root,j.id+".gguf")
        hashing.execute {
            var checked:Verified?=null;var error="internal_error"
            try{checked=verify(j,file)}catch(e:VerifyFailure){error=e.code}catch(_:OutOfMemoryError){error="low_memory"}catch(_:Exception){error="file_invalid"}
            ui.post {
                val v=checked
                if(pending!==j){runCatching{v?.fd?.close()};return@post}
                if(v==null){finish(j,error);return@post}
                val stillValid=valid(j);val fileOk=unchanged(v);val ramOk=enough(j.spec)
                if(!stillValid||!fileOk||!ramOk){runCatching{v.fd.close()};finish(j,if(!stillValid)"cancelled" else if(!fileOk)"file_changed" else "low_memory");return@post}
                val s=Warm(j.owner,j.id,v,SystemClock.elapsedRealtimeNanos().coerceAtLeast(1));session=s
                phase(j,"bind")
                val link=object:ServiceConnection{
                    override fun onServiceConnected(name:ComponentName,binder:IBinder){if(session!==s||pending!==j)return;s.remote=Messenger(binder);send(j,s)}
                    private fun lost(code:String){if(session===s){val p=pending;if(p!=null)finish(p,code)else dropSession()}}
                    override fun onServiceDisconnected(name:ComponentName){lost("service_lost")}
                    override fun onBindingDied(name:ComponentName){lost("service_lost")}
                    override fun onNullBinding(name:ComponentName){lost("engine_unavailable")}
                }
                s.connection=link
                s.bound=runCatching{app.bindService(Intent(app,FrogInferenceService::class.java).putExtra("clientUid",Process.myUid()),link,Context.BIND_AUTO_CREATE)}.getOrDefault(false)
                if(!s.bound)finish(j,"bind_failed")
            }
        }
    }
    fun register(engine:FlutterEngine){MethodChannel(engine.dartExecutor.binaryMessenger,"ru.meshup/frog_intelligence").setMethodCallHandler{call,result->
        when(call.method){
          "info"->{root.mkdirs();val m=mem;val owner=call.argument<String>("owner")?:"";result.success(mapOf("supported" to supported,"freeDisk" to root.usableSpace,"freeRam" to (m.availMem-m.threshold).coerceAtLeast(0),"low" to m.lowMemory,"directory" to root.absolutePath,"gemmaTermsAccepted" to (validOwner(owner)&&termsAccepted(owner))))}
          "acceptGemmaTerms"->{val owner=call.argument<String>("owner")?:"";val sha=call.argument<String>("termsSha")?:"";result.success(call.argument<Boolean>("accepted")==true&&acceptTerms(owner,sha))}
          "progress"->{val owner=call.argument<String>("owner")?:"";val j=pending;result.success(if(j!=null&&j.owner==owner&&valid(j))mapOf("phase" to j.phase,"code" to "running","percent" to j.percent,"tokens" to j.tokens,"warm" to j.warm)else null)}
          "cancel"->{cancel();result.success(true)}
          "memoryGet","memorySet","memoryClear"->{val owner=call.argument<String>("owner")?:"";val values=call.argument<List<*>>("values")?:emptyList<Any>()
            if(closed||!Regex("[0-9a-f]{64}").matches(owner)||!owns(owner)||values.size>allowed.size||!values.all{it in allowed}){result.success(null);return@setMethodCallHandler}
            val ticket=epoch; disk.execute {val value=runCatching {val f=File(memoryRoot,owner)
                if(!owns(owner)||ticket!=epoch)emptyList<String>() else when(call.method){
                  "memoryGet"->if(f.isFile && f.length()<600)f.readLines().filter{it in allowed}.distinct() else emptyList()
                  "memoryClear"->{f.delete();emptyList()}
                  else->{check(memoryRoot.isDirectory||memoryRoot.mkdirs());val a=android.util.AtomicFile(f);val os=a.startWrite()
                    try{os.write(values.joinToString("\n").toByteArray(Charsets.UTF_8));a.finishWrite(os)}catch(e:Exception){a.failWrite(os);throw e};values.filterIsInstance<String>()}
                }}.getOrNull();ui.post{result.success(if(ticket==epoch&&owns(owner))value else null)}}
          }
          "answer"->{
            val owner=call.argument<String>("owner")?:"";val id=call.argument<String>("model")?:"";val spec=specs[id];val text=call.argument<String>("message")?:""
            val error=when{spec==null||text.isBlank()||text.length>700->"invalid_request";!validOwner(owner)->"unauthorized";!supported->"unsupported";!termsAccepted(owner)->"terms_required";pending!=null->"busy";else->null}
            if(error!=null){result.success(resultMap(error,"idle"));return@setMethodCallHandler}
            val s=session;val warm=reusable&&s!=null&&s.owner==owner&&s.id==id&&s.remote!=null&&unchanged(s.verified)
            if(!enough(spec!!,warm)){dropSession();result.success(resultMap("low_memory","idle"));return@setMethodCallHandler}
            val input=text.toByteArray(Charsets.UTF_8);if(input.size>1600){input.fill(0);result.success(resultMap("invalid_request","idle"));return@setMethodCallHandler}
            idleLease++;val job=Job(++nextSerial,owner,id,spec,input,result);pending=job;liveSerial=job.serial;epoch++
            watchdog(job);if(pending===job)start(job)
          }
          else->result.notImplemented()
        }
    }}
}
