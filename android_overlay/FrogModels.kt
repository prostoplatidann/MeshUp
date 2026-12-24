package ru.meshup.meshup_app

import android.app.ActivityManager
import android.app.Service
import android.content.*
import android.os.*
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest
import java.util.concurrent.Executors
import org.json.JSONObject

/** All execution happens in an Android isolated UID without the app's network,
 * private files, vault, diary or media permissions. The only model handle it
 * receives is read-only. Responses are data and cannot trigger Android intents. */
internal class FrogNative {
    companion object {
        init { System.loadLibrary("meshup_frog") }
        @JvmStatic external fun ticket(): Long
        @JvmStatic external fun cancel()
        @JvmStatic external fun answer(modelFdPath:String,input:ByteArray,ticket:Long):ByteArray?
    }
}

class FrogInferenceService:Service() {
    private val worker=Executors.newSingleThreadExecutor()
    @Volatile private var dead=false
    private val busy=java.util.concurrent.atomic.AtomicBoolean()
    private val messenger by lazy { Messenger(Handler(Looper.getMainLooper()){m ->
        if(m.what==2){runCatching{FrogNative.cancel()};return@Handler true}
        if(m.what!=1 || dead)return@Handler true
        val reply=m.replyTo?:return@Handler true
        @Suppress("DEPRECATION")
        val model=m.data.getParcelable<ParcelFileDescriptor>("model")?:return@Handler true
        val prompt=m.data.getByteArray("input")
        if(prompt==null||prompt.size !in 1..1600||!busy.compareAndSet(false,true)){model.close();return@Handler true}
        val token=runCatching{FrogNative.ticket()}.getOrNull()
        worker.execute {
            val value=try { model.use { if(dead||token==null)null else FrogNative.answer("/proc/self/fd/"+it.fd,prompt,token) } }
                catch(_:OutOfMemoryError){null} catch(_:Exception){null} catch(_:LinkageError){null}
            prompt.fill(0);busy.set(false)
            if(!dead)runCatching{reply.send(Message.obtain(null,1).apply{data=Bundle().apply{if(value!=null&&value.size<=1500)putByteArray("answer",value)}})}
        };true }) }
    override fun onBind(intent:Intent)=messenger.binder
    override fun onDestroy(){dead=true;runCatching{FrogNative.cancel()};worker.shutdownNow();super.onDestroy()}
}

/** Main UI only handles explicit, bounded requests. No service is started on app launch. */
internal class FrogModels(private val app:MainActivity,private val owns:(String)->Boolean){
    private val root get()=File(app.noBackupFilesDir,"frog_models_v1")
    private val memoryRoot get()=File(app.noBackupFilesDir,"frog_preferences_v1")
    private val ui=Handler(Looper.getMainLooper())
    private val disk=Executors.newSingleThreadExecutor()
    private val specs=mapOf("q06" to Spec(639446688,1500,"9465e63a22add5354d9bb4b99e90117043c7124007664907259bd16d043bb031"),
        "q17" to Spec(1834426016,3100,"061b54daade076b5d3362dac252678d17da8c68f07560be70818cace6590cb1a"),
        "q4" to Spec(2497280256,4500,"7485fe6f11af29433bc51cab58009521f205840f5b4ae3a32fa7f92e8534fdf5"))
    data class Spec(val bytes:Long,val ram:Int,val sha:String)
    private var bound:ServiceConnection?=null
    private var remote:Messenger?=null
    private var pending:MethodChannel.Result?=null
    @Volatile private var epoch=0L
    private val mem get()=ActivityManager.MemoryInfo().also {(app.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager).getMemoryInfo(it)}
    private val supported get()=Process.is64Bit()&&Build.SUPPORTED_64_BIT_ABIS.any{it=="arm64-v8a"||it=="x86_64"}
    private fun enough(s:Spec):Boolean{val m=mem;return supported&&!m.lowMemory&&m.availMem>m.threshold+s.ram.toLong()*1048576L}
    private fun finish(result:ByteArray?){epoch++;val r=pending;pending=null
        remote?.let{runCatching{it.send(Message.obtain(null,2))}};remote=null
        bound?.let{runCatching{app.unbindService(it)}};bound=null;r?.success(result)}
    fun cancel(){finish(null)}
    fun forget(owner:String?){cancel();if(owner!=null&&Regex("[0-9a-f]{64}").matches(owner))disk.execute{File(memoryRoot,owner).delete()}}
    private val allowed=setOf("Наука","Приключения","Поэзия","Программирование","Фантастика","История")
    private fun checkFile(file:File,s:Spec,ticket:Long):Boolean{
        if(file.length()!=s.bytes)return false
        val h=MessageDigest.getInstance("SHA-256");file.inputStream().buffered(512*1024).use{input->
            val buf=ByteArray(512*1024);while(true){if(ticket!=epoch)return false;val n=input.read(buf);if(n<0)break;h.update(buf,0,n)}}
        return h.digest().joinToString(""){ "%02x".format(it) }==s.sha
    }
    fun register(engine:FlutterEngine){MethodChannel(engine.dartExecutor.binaryMessenger,"ru.meshup/frog_intelligence").setMethodCallHandler{call,result->
        when(call.method){
          "info"->{root.mkdirs();val m=mem;result.success(mapOf("supported" to supported,"freeDisk" to root.usableSpace,"freeRam" to (m.availMem-m.threshold).coerceAtLeast(0),"low" to m.lowMemory,"directory" to root.absolutePath))}
          "cancel"->{cancel();result.success(true)}
          "memoryGet","memorySet","memoryClear"->{val owner=call.argument<String>("owner")?:"";val values=call.argument<List<*>>("values")?:emptyList<Any>()
            if(!Regex("[0-9a-f]{64}").matches(owner)||!owns(owner)||values.size>allowed.size||!values.all{it in allowed}){result.success(null);return@setMethodCallHandler}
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
            if(spec==null||text.isBlank()||text.length>700||!owns(owner)||!enough(spec)||pending!=null||app.isFinishing||!app.hasWindowFocus()){result.success(null);return@setMethodCallHandler}
            val input=text.toByteArray(Charsets.UTF_8);if(input.size>1600){result.success(null);return@setMethodCallHandler}
            pending=result;val ticket=++epoch
            // Bound the entire request, including the potentially large digest, not only inference.
            ui.postDelayed({if(ticket==epoch)finish(null)},75000)
            val file=File(root,id+".gguf")
            // Reverify an installed file before mapping it; no path supplied by Dart.
            disk.execute {val ok=runCatching{checkFile(file,spec,ticket)}.getOrDefault(false)
              ui.post{if(ticket!=epoch)return@post
                if(!ok||!owns(owner)||!enough(spec)||!app.hasWindowFocus()){finish(null);return@post}
                val response=Messenger(Handler(Looper.getMainLooper()){m->
                    if(ticket==epoch)finish(if(owns(owner)&&app.hasWindowFocus())m.data.getByteArray("answer") else null);true})
                val connection=object:ServiceConnection{
                    override fun onServiceConnected(name:ComponentName,binder:IBinder){if(ticket!=epoch)return;remote=Messenger(binder)
                       val sent=runCatching{ParcelFileDescriptor.open(file,ParcelFileDescriptor.MODE_READ_ONLY).use{fd->
                          remote!!.send(Message.obtain(null,1).apply{replyTo=response;data=Bundle().apply{putParcelable("model",fd);putByteArray("input",input)}})}}.isSuccess;input.fill(0);if(!sent)finish(null)}
                    override fun onServiceDisconnected(name:ComponentName){if(ticket==epoch)finish(null)}
                    override fun onBindingDied(name:ComponentName){if(ticket==epoch)finish(null)}
                    override fun onNullBinding(name:ComponentName){if(ticket==epoch)finish(null)}
                }
                bound=connection;if(!runCatching{app.bindService(Intent(app,FrogInferenceService::class.java),connection,Context.BIND_AUTO_CREATE)}.getOrDefault(false)){finish(null);return@post}
              }}
          }
          else->result.notImplemented()
        }
    }}
}
