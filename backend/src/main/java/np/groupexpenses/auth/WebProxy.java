package np.groupexpenses.auth;

import jakarta.servlet.http.HttpServletRequest;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;

/**
 * Jhamgat Web talks to this API only through its own server (the BFF on web.jhamgat.com), which adds a shared
 * secret header. Browser sessions are only accepted with that header, so a web token is useless against the public
 * API, and only that server may tell us the browser's real IP.
 */
@Component
public class WebProxy {
    public static final String SECRET_HEADER = "X-Jhamgat-Web";
    public static final String IP_HEADER = "X-Jhamgat-Client-Ip";
    public static final String UA_HEADER = "X-Jhamgat-Client-Ua";

    private final byte[] secret;

    public WebProxy(@Value("${app.web.proxy-secret:}") String secret) {
        this.secret = secret == null || secret.length() < 32 ? null : secret.getBytes(StandardCharsets.UTF_8);
    }

    public boolean enabled() { return secret != null; }

    /** True only when the request carries the configured secret (constant-time compare). */
    public boolean trusted(HttpServletRequest req) {
        if (secret == null) return false;
        String h = req.getHeader(SECRET_HEADER);
        return h != null && MessageDigest.isEqual(secret, h.getBytes(StandardCharsets.UTF_8));
    }

    public String clientIp(HttpServletRequest req) {
        String ip = trusted(req) ? req.getHeader(IP_HEADER) : null;
        return clip(ip == null || ip.isBlank() ? req.getRemoteAddr() : ip.trim(), 64);
    }

    public String userAgent(HttpServletRequest req) {
        String ua = trusted(req) ? req.getHeader(UA_HEADER) : req.getHeader("User-Agent");
        return clip(ua, 255);
    }

    static String clip(String s, int n) { return s == null ? null : s.length() > n ? s.substring(0, n) : s; }
}
