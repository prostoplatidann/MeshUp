package ru.meshup.meshup_app;

import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.util.Arrays;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.zip.ZipEntry;
import java.util.zip.ZipInputStream;

/** Bounded EPUB container extraction. No member is ever written to disk. */
final class ReaderArchive {
    static final int INPUT_LIMIT = 12 * 1024 * 1024;
    private static final int EXPANDED_LIMIT = 16 * 1024 * 1024;
    private static final int XML_LIMIT = 2 * 1024 * 1024;
    private static final int ENTRY_LIMIT = 768;

    private static void must(boolean condition) throws IOException {
        if (!condition) throw new IOException("Invalid book");
    }

    static byte[] bounded(InputStream in, int limit) throws IOException {
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        byte[] block = new byte[16384];
        while (true) {
            int n = in.read(block);
            if (n < 0) break;
            must(n > 0 && n <= limit - out.size());
            out.write(block, 0, n);
        }
        return out.toByteArray();
    }

    private static int u16(byte[] b, int pos) {
        return (b[pos] & 255) | ((b[pos + 1] & 255) << 8);
    }

    private static long u32(byte[] b, int pos) {
        return (long)u16(b, pos) | ((long)u16(b, pos + 2) << 16);
    }

    // Reject incomplete/multi-volume/ZIP64 containers. Entry CRC and compressed
    // stream validation are then delegated to Java's ZIP implementation.
    private static int declaredEntries(byte[] bytes) throws IOException {
        must(bytes.length >= 22 && u32(bytes, 0) == 0x04034b50L);
        for (int p = bytes.length - 22; p >= Math.max(0, bytes.length - 65557); p--) {
            if (u32(bytes, p) != 0x06054b50L || p + 22 + u16(bytes,p+20) != bytes.length)
                continue;
            int count = u16(bytes,p+10);
            long size = u32(bytes,p+12);
            long offset = u32(bytes,p+16);
            must(u16(bytes,p+4) == 0 && u16(bytes,p+6) == 0 &&
                 u16(bytes,p+8) == count && count > 0 && count <= ENTRY_LIMIT &&
                 offset >= 0 && size >= 46L * count && offset + size == p &&
                 offset + 4 <= p && u32(bytes,(int)offset) == 0x02014b50L);
            return count;
        }
        throw new IOException("Invalid book");
    }

    static Map<String,byte[]> epub(byte[] bytes) throws IOException {
        return epub(bytes, EXPANDED_LIMIT, XML_LIMIT, ENTRY_LIMIT);
    }

    // Package-private limits also allow small, ordinary synthetic tests.
    static Map<String,byte[]> epub(byte[] bytes, int expandedLimit, int xmlLimit,
                                    int entryLimit) throws IOException {
        must(bytes.length <= INPUT_LIMIT);
        int expected = declaredEntries(bytes);
        Map<String,byte[]> accepted = new LinkedHashMap<>();
        Set<String> names = new HashSet<>();
        int expanded = 0;
        try (ZipInputStream zip = new ZipInputStream(new ByteArrayInputStream(bytes))) {
            ZipEntry entry;
            while ((entry = zip.getNextEntry()) != null) {
                String path = entry.getName();
                if (entry.isDirectory()) path = path.substring(0,path.length()-1);
                must(!path.isEmpty() && path.length() <= 512 &&
                    !path.startsWith("/") && !path.contains(":") && !path.contains("\\"));
                for (int i=0;i<path.length();i++) must(path.charAt(i)>=32);
                for (String part:path.split("/",-1))
                    must(!part.isEmpty() && !part.equals(".") && !part.equals(".."));
                must(names.add(path) && names.size() <= entryLimit);
                int remaining = expandedLimit - expanded;
                must(entry.getSize() < 0 || entry.getSize() <= remaining);
                String lower = path.toLowerCase(Locale.ROOT);
                boolean wanted = !entry.isDirectory() && (path.equals("mimetype")
                    || lower.endsWith(".xml") || lower.endsWith(".opf")
                    || lower.endsWith(".xhtml") || lower.endsWith(".html") || lower.endsWith(".htm"));
                byte[] data = bounded(zip, wanted ? Math.min(remaining,xmlLimit) : remaining);
                expanded += data.length;
                if (wanted) accepted.put(path,data);
                zip.closeEntry();
            }
        }
        must(names.size() == expected);
        must(Arrays.equals(accepted.get("mimetype"), "application/epub+zip".getBytes(StandardCharsets.UTF_8))
            && accepted.containsKey("META-INF/container.xml"));
        return accepted;
    }
}
