package ru.meshup.meshup_app

/** Pure, production-used limits and owner/file/phase probes. No Android context,
 * path or content. Uptime values are monotonic milliseconds, supplied by caller. */
internal object FrogRuntimePolicy {
    data class FileStamp(val dev:Long,val ino:Long,val size:Long,val mode:Int,val uid:Int,val links:Long,
        val mtime:Long,val mn:Long,val ctime:Long,val cn:Long)
    fun reusable(api:Int)=api>=27
    fun unchanged(expected:FileStamp,descriptor:FileStamp,pathEntry:FileStamp)=descriptor==expected&&pathEntry==expected
    fun enough(supported:Boolean,low:Boolean,available:Long,threshold:Long,coldMiB:Int,warm:Boolean):Boolean=
        supported&&!low&&available>=threshold&&available-threshold>=(if(warm)256L else coldMiB.toLong())*1048576L
    fun current(serial:Long,pending:Long?,live:Long,ownerValid:Boolean)=serial>0&&pending==serial&&live==serial&&ownerValid
    fun budget(phase:String,kind:Int):Long=when(phase){
        "verify"->when(kind){0->35000;1->60000;else->90000}
        "bind"->8000
        "load"->if(kind==0)30000 else 50000
        "context"->12000
        "prefill"->25000
        "generate"->if(kind==0)45000 else 60000
        else->8000
    }
    fun timeoutCode(phase:String)=when(phase){"verify"->"verify_timeout";"bind"->"bind_timeout";"load"->"load_timeout";"context"->"context_timeout";"prefill"->"prefill_timeout";"generate"->"generation_timeout";else->"service_lost"}
    class PhaseClock(private val kind:Int,start:Long){
        var phase="verify";private set
        var since=start;private set
        fun next(p:String,now:Long){
            val order=listOf("verify","bind","load","context","prefill","generate","complete")
            if(order.indexOf(p)>order.indexOf(phase)){phase=p;since=now}
        }
        fun expired(now:Long)=now-since>budget(phase,kind)
        fun failure()=timeoutCode(phase)
    }
}
