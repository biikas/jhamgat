package np.groupexpenses.auth;

import jakarta.servlet.http.HttpServletRequest;
import lombok.RequiredArgsConstructor;
import np.groupexpenses.common.ApiException;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;

import java.util.Map;

/** Linked devices: Jhamgat Web shows a QR code, the phone app scans and approves it. */
@RestController
@RequestMapping("/api/link")
@RequiredArgsConstructor
public class DeviceLinkController {
    private final DeviceLinkService links;
    private final WebProxy proxy;

    public record Qr(String qr) {}
    public record Poll(String linkId, String pollSecret) {}

    /** Public, but only through the Jhamgat Web server (it holds the proxy secret). */
    @PostMapping("/start")
    public Map<String, Object> start(HttpServletRequest req) {
        requireProxy(req);
        return links.start(proxy.clientIp(req), proxy.userAgent(req), false);
    }

    @PostMapping("/poll")
    public Map<String, Object> poll(HttpServletRequest req, @RequestBody Poll in) {
        requireProxy(req);
        return links.poll(in.linkId(), in.pollSecret());
    }

    /**
     * The desktop app (Windows/macOS) asks for a QR code itself, straight from the public API. Same 60-second,
     * one-time, rate-limited codes as the web; approving one makes a DESKTOP session.
     */
    @PostMapping("/desktop/start")
    public Map<String, Object> desktopStart(HttpServletRequest req) {
        return links.start(WebProxy.clip(req.getRemoteAddr(), 64), WebProxy.clip(req.getHeader("User-Agent"), 255), true);
    }

    @PostMapping("/desktop/poll")
    public Map<String, Object> desktopPoll(@RequestBody Poll in) {
        return links.poll(in.linkId(), in.pollSecret());
    }

    /** Phone only: who is asking to link? */
    @PostMapping("/inspect")
    public Map<String, Object> inspect(@RequestBody Qr in) {
        requirePhone();
        return links.inspect(in.qr());
    }

    @PostMapping("/approve")
    public Map<String, Object> approve(@RequestBody Qr in) {
        return links.approve(requirePhone(), in.qr());
    }

    private void requireProxy(HttpServletRequest req) {
        if (!proxy.trusted(req)) throw new ApiException(HttpStatus.FORBIDDEN, "WEB_ONLY", "Open web.jhamgat.com to link a browser.");
    }

    private static AuthSession requirePhone() {
        AuthSession s = AuthContext.session();
        if (s == null || s.isWeb()) throw ApiException.forbidden("Link new devices from the Jhamgat app on your phone.");
        return s;
    }
}
