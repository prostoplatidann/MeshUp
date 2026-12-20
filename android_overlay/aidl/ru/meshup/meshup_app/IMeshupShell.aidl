package ru.meshup.meshup_app;

/**
 * Runs inside the Shizuku user service (shell/ADB identity), where the Mi Fitness
 * folder under /sdcard/Android/data is readable. Returns a small text window around
 * the auth key so the installer page can parse it with the same module as file picks.
 */
interface IMeshupShell {
    String authKeyContext(String path, int radius);
}