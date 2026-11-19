package ru.meshup.meshup_app;

/** Persisted alongside the encrypted PIN record. No wall-clock input. */
final class PinPenalty {
    private PinPenalty() {}
    static long delayMillis(int failures) {
        if (failures < 5) return 0;
        if (failures == 5) return 30_000;
        if (failures <= 7) return 120_000;
        if (failures <= 9) return 600_000;
        return 1_800_000;
    }
    static long deadline(long stored, int failures, boolean sameBoot, long elapsed) {
        if (stored <= 0) return 0;
        return sameBoot ? stored : elapsed + delayMillis(failures);
    }
    static int secondsLeft(long deadline, long elapsed) {
        return (int)((Math.max(0, deadline - elapsed) + 999) / 1000);
    }
}
