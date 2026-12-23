package ru.meshup.meshup_app;

/** Process memory only. A ticket is invalid even if the same pupil signs in again. */
final class WatchShareGate {
    private long epoch;
    private String owner, node, payload;
    synchronized void session(String next) {
        if (next == null || !next.equals(owner)) { stop(); owner = next; }
    }
    synchronized void stop() { epoch++; node = null; payload = null; }
    synchronized long ticket(String expected) {
        return owner != null && owner.equals(expected) ? epoch : -1;
    }
    synchronized boolean current(long t) { return owner != null && t >= 0 && t == epoch; }
    synchronized boolean approve(long t, String confirmed, String actual, String value) {
        if (!current(t) || confirmed == null || confirmed.isEmpty() || !confirmed.equals(actual)) return false;
        node = confirmed; payload = value; return true;
    }
    synchronized boolean refresh(long t, String value) {
        if (!current(t) || node == null) return false;
        payload = value; return true;
    }
    synchronized String read(long t, String actual) {
        return current(t) && node != null && node.equals(actual) ? payload : null;
    }
}
