package np.groupexpenses.link;

import javax.net.ssl.*;
import java.io.*;
import java.net.*;
import java.nio.charset.StandardCharsets;
import java.util.*;

/**
 * A tiny HTTP/1.1 GET client for link previews that only talks to the public internet. Every address the name
 * resolves to must be public (no loopback, private, link-local, carrier-grade NAT, multicast or reserved ranges, and
 * not our own servers' network), and the connection goes to the address that was checked, so a DNS answer that
 * changes between the check and the connection can't reach inside. Ports 80 and 443 only, at most 4 redirects (each
 * checked again), a size cap and an overall time limit.
 */
final class SafeFetch {
    record Response(int status, URI uri, Map<String, String> headers, byte[] body, boolean truncated) {
        String type() {
            String t = headers.getOrDefault("content-type", "");
            int semi = t.indexOf(';');
            return (semi < 0 ? t : t.substring(0, semi)).trim().toLowerCase(Locale.ROOT);
        }
    }

    static final String AGENT = "Mozilla/5.0 (compatible; JhamgatLinkPreview/1.0; +https://jhamgat.com)";
    private static final int MAX_HEADER = 32 * 1024;

    private SafeFetch() {}

    static Response get(URI uri, String accept, int maxBytes, long deadlineMillis) throws IOException {
        for (int hop = 0; hop < 5; hop++) {
            Response r = once(uri, accept, maxBytes, deadlineMillis);
            if (r.status() >= 300 && r.status() < 400 && r.headers().containsKey("location")) {
                if (hop == 4) throw new IOException("too many redirects");
                uri = uri.resolve(r.headers().get("location").trim().replace(" ", "%20"));
                continue;
            }
            return r;
        }
        throw new IOException("too many redirects");
    }

    static URI check(String url) throws IOException {
        URI u;
        try {
            u = new URI(url.trim()).normalize();
        } catch (URISyntaxException e) {
            throw new IOException("bad url");
        }
        String scheme = u.getScheme() == null ? "" : u.getScheme().toLowerCase(Locale.ROOT);
        if (!scheme.equals("http") && !scheme.equals("https")) throw new IOException("scheme");
        if (u.getHost() == null || u.getRawUserInfo() != null) throw new IOException("host");
        int port = u.getPort();
        if (port != -1 && port != 80 && port != 443) throw new IOException("port");
        return u;
    }

    private static Response once(URI uri, String accept, int maxBytes, long deadline) throws IOException {
        uri = check(uri.toString());
        String host = uri.getHost();
        if (host.startsWith("[") && host.endsWith("]")) host = host.substring(1, host.length() - 1);
        boolean https = uri.getScheme().equalsIgnoreCase("https");
        int port = uri.getPort() == -1 ? (https ? 443 : 80) : uri.getPort();
        InetAddress[] all = InetAddress.getAllByName(host);
        if (all.length == 0) throw new IOException("no address");
        for (InetAddress a : all) if (!isPublic(a)) throw new IOException("not public");
        InetAddress target = all[0];

        Socket raw = new Socket();
        try {
            raw.connect(new InetSocketAddress(target, port), (int) Math.max(1000, Math.min(4000, deadline - System.currentTimeMillis())));
            raw.setSoTimeout(4000);
            Socket s = raw;
            if (https) {
                SSLSocket ssl = (SSLSocket) ((SSLSocketFactory) SSLSocketFactory.getDefault()).createSocket(raw, host, port, true);
                SSLParameters p = ssl.getSSLParameters();
                p.setEndpointIdentificationAlgorithm("HTTPS");
                try {
                    p.setServerNames(List.of(new SNIHostName(host)));
                } catch (IllegalArgumentException ignored) {
                    // An IP literal has no server name.
                }
                ssl.setSSLParameters(p);
                ssl.startHandshake();
                s = ssl;
            }
            String path = uri.getRawPath() == null || uri.getRawPath().isEmpty() ? "/" : uri.getRawPath();
            if (uri.getRawQuery() != null) path += "?" + uri.getRawQuery();
            String hostHeader = uri.getPort() == -1 ? uri.getHost() : uri.getHost() + ":" + uri.getPort();
            String req = "GET " + path + " HTTP/1.1\r\nHost: " + hostHeader + "\r\nUser-Agent: " + AGENT + "\r\nAccept: " + accept
                    + "\r\nAccept-Language: en,ne;q=0.8\r\nAccept-Encoding: identity\r\nConnection: close\r\n\r\n";
            OutputStream out = s.getOutputStream();
            out.write(req.getBytes(StandardCharsets.ISO_8859_1));
            out.flush();
            InputStream in = new BufferedInputStream(s.getInputStream());

            // Status line and headers.
            ByteArrayOutputStream head = new ByteArrayOutputStream();
            int last4 = 0;
            while (last4 != 0x0d0a0d0a) {
                if (System.currentTimeMillis() > deadline) throw new IOException("timeout");
                int b = in.read();
                if (b < 0) throw new IOException("closed");
                head.write(b);
                if (head.size() > MAX_HEADER) throw new IOException("headers too big");
                last4 = (last4 << 8) | b;
            }
            String[] lines = head.toString(StandardCharsets.ISO_8859_1).split("\r\n");
            String[] statusParts = lines[0].split(" ", 3);
            if (statusParts.length < 2 || !statusParts[0].startsWith("HTTP/")) throw new IOException("not http");
            int status = Integer.parseInt(statusParts[1].trim());
            Map<String, String> headers = new HashMap<>();
            for (int i = 1; i < lines.length; i++) {
                int c = lines[i].indexOf(':');
                if (c > 0) headers.put(lines[i].substring(0, c).trim().toLowerCase(Locale.ROOT), lines[i].substring(c + 1).trim());
            }
            if (status >= 300 && status < 400) return new Response(status, uri, headers, new byte[0], false);

            // Body: chunked or plain, up to maxBytes.
            ByteArrayOutputStream body = new ByteArrayOutputStream();
            boolean truncated = false;
            if ("chunked".equalsIgnoreCase(headers.getOrDefault("transfer-encoding", ""))) {
                while (true) {
                    String size = readLine(in, deadline);
                    int semi = size.indexOf(';');
                    int n = Integer.parseInt((semi < 0 ? size : size.substring(0, semi)).trim(), 16);
                    if (n == 0) break;
                    int keep = Math.min(n, maxBytes - body.size());
                    copy(in, body, keep, deadline);
                    if (keep < n) {
                        truncated = true;
                        break;
                    }
                    readLine(in, deadline);
                }
            } else {
                long len = -1;
                try {
                    len = Long.parseLong(headers.getOrDefault("content-length", "-1"));
                } catch (NumberFormatException ignored) {}
                int want = len >= 0 ? (int) Math.min(len, maxBytes) : maxBytes;
                copy(in, body, want, deadline);
                truncated = len > maxBytes || (len < 0 && body.size() >= maxBytes);
            }
            return new Response(status, uri, headers, body.toByteArray(), truncated);
        } finally {
            try {
                raw.close();
            } catch (IOException ignored) {}
        }
    }

    private static String readLine(InputStream in, long deadline) throws IOException {
        StringBuilder sb = new StringBuilder();
        while (true) {
            if (System.currentTimeMillis() > deadline) throw new IOException("timeout");
            int b = in.read();
            if (b < 0 || b == '\n') break;
            if (b != '\r') sb.append((char) b);
            if (sb.length() > 1024) throw new IOException("line too long");
        }
        return sb.toString();
    }

    private static void copy(InputStream in, ByteArrayOutputStream out, int n, long deadline) throws IOException {
        byte[] buf = new byte[8192];
        while (n > 0) {
            if (System.currentTimeMillis() > deadline) throw new IOException("timeout");
            int r = in.read(buf, 0, Math.min(buf.length, n));
            if (r < 0) break;
            out.write(buf, 0, r);
            n -= r;
        }
    }

    static boolean isPublic(InetAddress a) {
        if (a.isAnyLocalAddress() || a.isLoopbackAddress() || a.isLinkLocalAddress() || a.isSiteLocalAddress() || a.isMulticastAddress()) return false;
        byte[] b = a.getAddress();
        if (b.length == 4) {
            int x = b[0] & 0xff, y = b[1] & 0xff, z = b[2] & 0xff;
            if (x == 0 || x == 10 || x == 127 || x >= 224) return false;
            if (x == 100 && y >= 64 && y <= 127) return false;          // carrier-grade NAT
            if (x == 169 && y == 254) return false;
            if (x == 172 && y >= 16 && y <= 31) return false;
            if (x == 192 && y == 168) return false;
            if (x == 192 && y == 0 && (z == 0 || z == 2)) return false;
            if (x == 198 && (y == 18 || y == 19)) return false;
            if (x == 198 && y == 51 && z == 100) return false;
            if (x == 203 && y == 0 && z == 113) return false;
            if (x == 103 && y == 198 && z == 9) return false;            // our own servers' public addresses
            return true;
        }
        // IPv6: global unicast (2000::/3) only, minus documentation and transition ranges.
        int first = b[0] & 0xff;
        if ((first & 0xe0) != 0x20) return false;
        if (first == 0x20 && (b[1] & 0xff) == 0x01 && (b[2] & 0xff) == 0x0d && (b[3] & 0xff) == 0xb8) return false;
        if (first == 0x20 && (b[1] & 0xff) == 0x02) return false;        // 6to4 can wrap private IPv4
        return true;
    }
}
