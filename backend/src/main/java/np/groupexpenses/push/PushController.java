package np.groupexpenses.push;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.common.Auth;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;

import java.time.Instant;
import java.util.Map;

/** The app registers its push token after sign-in (and whenever Firebase rotates it), and removes it on sign-out. */
@RestController
@RequestMapping("/api/me/push-tokens")
@RequiredArgsConstructor
public class PushController {
    private final PushTokenRepository tokens;
    private final PushService push;
    private final np.groupexpenses.insights.UninstallRecorder uninstalls;

    public record TokenIn(String token, String platform, String tone) {}

    @PostMapping
    @Transactional
    public Map<String, Object> register(@Auth Long userId, @RequestBody TokenIn in) {
        if (in.token() == null || in.token().isBlank() || in.token().length() > 512) throw ApiException.bad("TOKEN_INVALID", "Invalid push token.");
        // A token belongs to one device; if someone else signs in on that phone, it moves to them.
        PushToken t = tokens.findByToken(in.token()).orElseGet(PushToken::new);
        t.setToken(in.token());
        t.setUserId(userId);
        t.setPlatform("IOS".equalsIgnoreCase(in.platform()) ? "IOS" : "ANDROID");
        // Older apps don't send a sound: keep what the device had. "jhamgat" (or anything unknown) is the classic sound.
        if (in.tone() != null) t.setTone(PushService.TONES.contains(in.tone()) ? in.tone() : null);
        t.setLastSeenAt(Instant.now());
        boolean fresh = t.getId() == null;
        tokens.save(t);
        if (fresh) uninstalls.back(userId); // a new phone token: if this person had uninstalled, they're back
        return Map.of("registered", true, "pushEnabled", push.isEnabled());
    }

    /** "Send a test notification" in the app's notification settings: checks sound and delivery on this person's phones. */
    @PostMapping("/test")
    public Map<String, Object> test(@Auth Long userId) {
        return Map.of("pushEnabled", push.isEnabled(), "devices", push.sendTest(userId));
    }

    @DeleteMapping
    @Transactional
    public Map<String, Object> unregister(@Auth Long userId, @RequestBody TokenIn in) {
        tokens.findByToken(in.token() == null ? "" : in.token()).filter(t -> t.getUserId().equals(userId)).ifPresent(tokens::delete);
        return Map.of("removed", true);
    }
}
