package ru.meshup.meshup_app
fun main(){
    val p=FrogRuntimePolicy
    val file=FrogRuntimePolicy.FileStamp(1,2,639446688,32768,10000,1,100,20,110,30)
    check(p.reusable(27)&&p.reusable(36)&&!p.reusable(24)&&!p.reusable(26))
    check(p.unchanged(file,file,file))
    check(!p.unchanged(file,file.copy(cn=31),file.copy(cn=31))) // same-second mutation
    check(!p.unchanged(file,file,file.copy(ino=3))) // path atomically replaced despite old FD
    check(!p.unchanged(file,file.copy(size=100),file.copy(size=100)))
    check(!p.unchanged(file,file.copy(links=0),file)) // unlinked old inode
    val mib=1048576L
    check(p.enough(true,false,2000*mib,200*mib,1500,false))
    check(!p.enough(true,false,1000*mib,200*mib,1500,false))
    check(p.enough(true,false,1000*mib,200*mib,1500,true)) // already resident, fresh context headroom
    check(!p.enough(true,false,400*mib,200*mib,1500,true))
    check(!p.enough(false,false,4000*mib,200*mib,1500,true)&&!p.enough(true,true,4000*mib,200*mib,1500,true))
    check(p.current(5,5,5,true)&&!p.current(5,6,6,true)&&!p.current(5,null,0,true)&&!p.current(5,5,5,false))
    val phase=FrogRuntimePolicy.PhaseClock(0,100)
    check(!phase.expired(35100)&&phase.expired(35101)&&phase.failure()=="verify_timeout")
    phase.next("bind",500);check(!phase.expired(8500)&&phase.expired(8501)&&phase.failure()=="bind_timeout")
    phase.next("load",800);phase.next("load",10000);check(phase.since==800L&&phase.expired(30801)&&phase.failure()=="load_timeout")
    phase.next("context",31000);check(!phase.expired(43000)&&phase.expired(43001)&&phase.failure()=="context_timeout")
    phase.next("prefill",44000);check(phase.failure()=="prefill_timeout")
    phase.next("generate",70000);phase.next("generate",100000);phase.next("load",110000);check(phase.phase=="generate"&&phase.since==70000L&&!phase.expired(115000)&&phase.expired(115001)&&phase.failure()=="generation_timeout")
    check(p.budget("verify",2)>p.budget("verify",0)&&p.timeoutCode("idle")=="service_lost")
    println("FROG_RUNTIME_POLICY_PASS: 19 groups")
}
