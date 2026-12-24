// Host compiler check: compile together with real FrogMediaPresence.kt and Android/Flutter APIs.
package ru.meshup.meshup_app
fun main() {
    val states = listOf<Boolean?>(true, false, null)
    var count=0
    for (supports in listOf(false,true)) for (s in states) for (m in states) {
        val expected = if (!supports) s else if (s==true || m==true) true else if(s==false && m==false) false else null
        val result=FrogMediaSnapshot.combine(s,m,supports)
        check(result.active==expected) { "$supports $s $m: $result != $expected" }
        check(result.streamActive==s && result.mediaActive==(if(supports)m else null))
        val why = if(expected==true) "active" else if(expected==false) "inactive" else if(s==null && (!supports || m==null)) "unavailable" else "partial"
        check(result.reason==why)
        check(result.diagnostic().keys==setOf("active","streamActive","mediaActive","reason"))
        count++
    }
    for (reason in listOf("not_resumed","not_focused","host_unavailable","service_unavailable","unavailable")) {
        val r=FrogMediaSnapshot.unavailable(reason)
        check(r.active==null && r.streamActive==null && r.mediaActive==null && r.reason==reason)
        count++
    }
    println("PASS $count media truth-table/unknown diagnostic cases")
}
