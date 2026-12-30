package np.groupexpenses.auth;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.constraints.NotBlank;
import lombok.RequiredArgsConstructor;
import np.groupexpenses.activity.ActivityService;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.common.Auth;
import np.groupexpenses.common.Hashing;
import np.groupexpenses.user.MeController;
import np.groupexpenses.user.User;
import np.groupexpenses.user.UserRepository;
import org.springframework.http.HttpStatus;
import org.springframework.validation.annotation.Validated;
import org.springframework.web.bind.annotation.*;

import java.time.Instant;
import java.util.List;
import java.util.Map;

@RestController
@RequestMapping("/api/auth")
@RequiredArgsConstructor
@Validated
public class AuthController {
    private final OtpService otp;
    private final UserRepository users;
    private final AuthSessionRepository sessions;
    private final MeController me;
    private final ActivityService activity;

    public record OtpRequest(@NotBlank String phone) {}
    /** client "DESKTOP": the Jhamgat desktop app signing in with a code, for an account made on the phone. */
    public record OtpVerify(@NotBlank String phone, @NotBlank String code, String deviceName, String client) {}
    public record CodeOnly(@NotBlank String code) {}

    @PostMapping("/otp/request")
    public Map<String, Object> request(@RequestBody OtpRequest body) {
        String phone = OtpService.normalisePhone(body.phone());
        rejectIfSuspended(users.findByPhone(phone).orElse(null));
        return otp.send(phone, "LOGIN", null);
    }

    /** Suspended by an admin: no code is sent and no session is issued. */
    private static void rejectIfSuspended(User user) {
        if (user != null && user.getSuspendedAt() != null) {
            throw new ApiException(HttpStatus.FORBIDDEN, "ACCOUNT_SUSPENDED",
                    "This account is suspended. Contact Jhamgat support if you think this is a mistake.");
        }
    }

    // Not @Transactional: a failed attempt must stay counted when the error propagates.
    @PostMapping("/otp/verify")
    public Map<String, Object> verify(@RequestBody OtpVerify body, HttpServletRequest req) {
        String phone = OtpService.normalisePhone(body.phone());
        otp.verify(phone, "LOGIN", body.code());
        User user = users.findByPhone(phone).orElse(null);
        rejectIfSuspended(user);
        if ("DESKTOP".equals(body.client())) return desktopSession(user, req);
        boolean isNew = user == null;
        if (isNew) {
            user = new User();
            user.setPhone(phone);
            user = users.save(user);
        }
        String token = Hashing.randomToken();
        AuthSession s = new AuthSession();
        s.setUserId(user.getId());
        s.setTokenHash(Hashing.sha256(token));
        s.setDeviceName(body.deviceName() == null ? "Android phone" : body.deviceName());
        sessions.save(s);
        boolean needsProfile = user.getDisplayName() == null || user.getTermsAcceptedAt() == null;
        return Map.of("token", token, "isNewUser", isNew, "needsProfile", needsProfile, "user", me.view(user));
    }

    /** Signing out a phone also logs out the browsers it linked. A browser logging out affects only itself. */
    /**
     * Signing in on the desktop app with a code: only for an account set up on the phone (the app is where people
     * join, accept the terms and manage devices). The phone hears about it and can log the computer out from
     * Linked devices; money settings, calls and the like stay on the phone, as for linked browsers.
     */
    private Map<String, Object> desktopSession(User user, HttpServletRequest req) {
        if (user == null || user.getDisplayName() == null || user.getTermsAcceptedAt() == null) {
            throw new ApiException(HttpStatus.FORBIDDEN, "NO_ACCOUNT",
                    "Set up Jhamgat on your phone first, then sign in here with the same number.");
        }
        String ua = WebProxy.clip(req.getHeader("User-Agent"), 255);
        String token = Hashing.randomToken();
        AuthSession s = new AuthSession();
        s.setUserId(user.getId());
        s.setTokenHash(Hashing.sha256(token));
        s.setKind(AuthSession.Kind.DESKTOP);
        s.setDeviceName(DeviceLinkService.desktopName(ua));
        s.setUserAgent(ua);
        s.setClientIp(WebProxy.clip(req.getRemoteAddr(), 64));
        s.setRecentAuthAt(null);
        sessions.save(s);
        activity.notify(user.getId(), "ACCOUNT", "DEVICE_LINKED", "New computer signed in",
                s.getDeviceName() + (s.getClientIp() == null ? "" : " · " + s.getClientIp())
                        + ". Not you? Open Linked devices and log it out.", null, null, "SESSION", null, false);
        return Map.of("token", token, "isNewUser", false, "needsProfile", false, "user", me.view(user));
    }

    @PostMapping("/logout")
    public void logout() {
        revokeWithLinked(AuthContext.session());
    }

    private void revokeWithLinked(AuthSession s) {
        Instant now = Instant.now();
        s.setRevokedAt(now);
        sessions.save(s);
        if (!s.isWeb()) {
            for (AuthSession w : sessions.findByLinkedBySessionIdAndRevokedAtIsNull(s.getId())) {
                w.setRevokedAt(now);
                sessions.save(w);
            }
        }
    }

    /** The current browser's own session: when it was linked and when it will be logged out. */
    @GetMapping("/me-session")
    public Map<String, Object> meSession() {
        AuthSession s = AuthContext.session();
        Map<String, Object> v = new java.util.LinkedHashMap<>();
        v.put("id", s.getId());
        v.put("kind", s.getKind());
        v.put("deviceName", s.getDeviceName());
        v.put("createdAt", s.getCreatedAt());
        v.put("expiresAt", s.getExpiresAt());
        return v;
    }

    @GetMapping("/sessions")
    public List<Map<String, Object>> list(@Auth Long userId) {
        Long current = AuthContext.session().getId();
        Instant now = Instant.now();
        return sessions.findByUserIdAndRevokedAtIsNullOrderByLastSeenAtDesc(userId).stream()
                .filter(s -> s.getExpiresAt() == null || s.getExpiresAt().isAfter(now))
                .map(s -> {
                    Map<String, Object> v = new java.util.LinkedHashMap<>();
                    v.put("id", s.getId());
                    v.put("deviceName", s.getDeviceName());
                    // Phones list kind WEB under Linked devices; the desktop app belongs there too.
                    v.put("kind", s.isDesktop() ? AuthSession.Kind.WEB : s.getKind());
                    v.put("client", s.getKind());
                    v.put("createdAt", s.getCreatedAt());
                    v.put("lastSeenAt", s.getLastSeenAt());
                    v.put("expiresAt", s.getExpiresAt());
                    v.put("ip", s.getClientIp());
                    v.put("current", s.getId().equals(current));
                    return v;
                })
                .toList();
    }

    @DeleteMapping("/sessions/{id}")
    public void revoke(@Auth Long userId, @PathVariable Long id) {
        AuthSession s = sessions.findById(id).filter(x -> x.getUserId().equals(userId))
                .orElseThrow(() -> ApiException.notFound("Session"));
        revokeWithLinked(s);
    }

    /** Linked devices → "Log out from all devices": every browser, the phone stays signed in. */
    @PostMapping("/sessions/revoke-web")
    public Map<String, Object> revokeWeb(@Auth Long userId) {
        int n = 0;
        for (AuthSession s : sessions.findByUserIdAndRevokedAtIsNullOrderByLastSeenAtDesc(userId)) {
            if (s.isWeb()) {
                s.setRevokedAt(Instant.now());
                sessions.save(s);
                n++;
            }
        }
        return Map.of("signedOut", n);
    }

    @PostMapping("/sessions/revoke-others")
    public Map<String, Object> revokeOthers(@Auth Long userId) {
        Long current = AuthContext.session().getId();
        int n = 0;
        for (AuthSession s : sessions.findByUserIdAndRevokedAtIsNullOrderByLastSeenAtDesc(userId)) {
            if (!s.getId().equals(current)) {
                s.setRevokedAt(Instant.now());
                sessions.save(s);
                n++;
            }
        }
        return Map.of("signedOut", n);
    }

    /** Recent authentication: required before changing receiving details or phone number. */
    @PostMapping("/reauth/request")
    public Map<String, Object> reauthRequest(@Auth Long userId) {
        User u = users.findById(userId).orElseThrow();
        return otp.send(u.getPhone(), "REAUTH", userId);
    }

    @PostMapping("/reauth/verify")
    public Map<String, Object> reauthVerify(@Auth Long userId, @RequestBody CodeOnly body) {
        User u = users.findById(userId).orElseThrow();
        otp.verify(u.getPhone(), "REAUTH", body.code());
        AuthSession s = AuthContext.session();
        s.setRecentAuthAt(Instant.now());
        sessions.save(s);
        return Map.of("recentAuthAt", s.getRecentAuthAt());
    }
}
