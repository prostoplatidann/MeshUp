package ru.meshup.meshup_app;

import java.io.*;
import java.nio.charset.StandardCharsets;
import java.security.*;
import java.util.Locale;

/** One narrow, OS-private cache directory. Imported ids and display names are never paths. */
final class PrivatePinCache {
    private final File root;
    PrivatePinCache(File cacheDir) { root = new File(cacheDir, "meshup_pins_v2"); }
    File file(String id) throws IOException {
        if (id == null || id.length() > 256 || id.isEmpty()) throw new IOException("invalid id");
        try {
            byte[] digest = MessageDigest.getInstance("SHA-256").digest(id.getBytes(StandardCharsets.UTF_8));
            StringBuilder name = new StringBuilder(64);
            for (byte b : digest) name.append(String.format(Locale.ROOT, "%02x", b & 255));
            return new File(root, name.toString());
        } catch (NoSuchAlgorithmException e) { throw new AssertionError(e); }
    }
    void save(String id, byte[] data) throws IOException {
        File target = file(id);
        if (data == null || data.length > 20*1024*1024 || data.length == 0) throw new IOException("invalid size");
        if (!root.isDirectory() && !root.mkdirs()) throw new IOException("private cache unavailable");
        File temp = File.createTempFile("pending-", ".tmp", root);
        try {
            try (FileOutputStream stream = new FileOutputStream(temp)) { stream.write(data); }
            if (!temp.renameTo(target)) throw new IOException("cannot commit private copy");
        } finally { if (temp.exists() && !temp.delete()) throw new IOException("cannot clean temporary copy"); }
    }
    void remove(String id) throws IOException {
        File target = file(id);
        if (target.exists() && !target.delete()) throw new IOException("cannot remove private copy");
    }
    File[] entries() throws IOException {
        if (!root.exists()) return new File[0];
        File[] children = root.listFiles();
        if (children == null) throw new IOException("cannot enumerate private cache");
        return children;
    }
    void clear() throws IOException {
        if (!root.exists()) return;
        for (File f : entries()) if (!f.delete()) throw new IOException("cannot erase private copy");
        if (!root.delete()) throw new IOException("cannot remove cache directory");
    }
}
