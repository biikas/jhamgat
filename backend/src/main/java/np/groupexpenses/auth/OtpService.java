package np.groupexpenses.auth;

import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.common.Hashing;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Duration;
import java.time.Instant;
import java.util.LinkedHashMap;
import java.util.Map;

/**
 * One-time codes for sign-in, re-authentication and phone change.
 * Codes go out by SMS through Sparrow when it is configured; otherwise they are only logged (and, in the dev
 * profile, returned in the response).
 */
@Slf4j
@Service
@RequiredArgsConstructor
public class OtpService {
    /** A code is valid for one minute; a new one can be requested once it has expired. */
    static final int CODE_TTL_SECONDS = 60;
    static final int RESEND_COOLDOWN_SECONDS = 60;
    /** The first code plus three resends. After that the number is blocked for {@link #BLOCK_HOURS}. */
    static final int MAX_RESENDS = 3;
    static final int BLOCK_HOURS = 3;
    static final int MAX_ATTEMPTS = 5;

    private final OtpChallengeRepository challenges;

    private final np.groupexpenses.sms.SmsSender sms;

    @Value("${app.otp.expose-in-response:false}")
    private boolean exposeCode;

    /**
     * A fixed code (e.g. 123456). While SMS is not live it applies to every phone; once Sparrow is live it applies
     * only to {@link #fixedCodePhones} (the Play Store reviewer's test number), and no SMS is sent to those.
     */
    @Value("${app.otp.fixed-code:}")
    private String fixedCode;

    /** Comma-separated E.164 numbers that keep the fixed code when SMS is live. */
    @Value("${app.otp.fixed-code-phones:}")
    private String fixedCodePhones;

    private boolean usesFixedCode(String phone) {
        if (fixedCode == null || !fixedCode.matches("\\d{6}")) return false;
        if (!sms.isLive()) return true;
        for (String p : fixedCodePhones.split(",")) {
            if (!p.isBlank() && p.trim().equals(phone)) return true;
        }
        return false;
    }

    /** Normalises Nepali mobile numbers to E.164 (+977 9XXXXXXXXX). */
    public static String normalisePhone(String raw) {
        if (raw == null) throw invalidPhone();
        String digits = raw.replaceAll("[^0-9]", "");
        if (digits.startsWith("977") && digits.length() == 13) digits = digits.substring(3);
        if (digits.length() != 10 || !digits.startsWith("9")) throw invalidPhone();
        return "+977" + digits;
    }

    private static ApiException invalidPhone() {
        return ApiException.bad("INVALID_PHONE", "Enter a 10-digit Nepali mobile number, like 98XXXXXXXX.");
    }

    @Transactional
    public Map<String, Object> send(String phone, String purpose, Long userId) {
        Instant now = Instant.now();
        boolean exempt = usesFixedCode(phone) && sms.isLive();
        Streak st = streak(phone, now);
        if (!exempt && st.sends() > MAX_RESENDS) {
            long wait = Duration.between(now, st.last().plus(Duration.ofHours(BLOCK_HOURS))).toSeconds();
            throw blocked(wait);
        }
        var last = challenges.findFirstByPhoneAndPurposeOrderByCreatedAtDesc(phone, purpose);
        if (last.isPresent()) {
            long since = Duration.between(last.get().getCreatedAt(), now).toSeconds();
            if (since < RESEND_COOLDOWN_SECONDS) {
                throw new ApiException(HttpStatus.TOO_MANY_REQUESTS, "RESEND_COOLDOWN",
                        "Please wait before requesting another code.",
                        Map.of("retryAfterSeconds", RESEND_COOLDOWN_SECONDS - since));
            }
        }
        boolean fixed = usesFixedCode(phone);
        String code = fixed ? fixedCode : Hashing.randomDigits(6);
        OtpChallenge c = new OtpChallenge();
        c.setPhone(phone);
        c.setPurpose(purpose);
        c.setUserId(userId);
        c.setCodeHash(Hashing.sha256(phone + ":" + code));
        c.setExpiresAt(now.plusSeconds(CODE_TTL_SECONDS));
        challenges.save(c);
        if (fixed && sms.isLive()) {
            log.info("Fixed-code test number {} signed in for {}; no SMS sent", phone, purpose);
        } else {
            sms.send(phone, "Your Jhamgat code is " + code + ". It expires in " + CODE_TTL_SECONDS
                    + " seconds. Don't share it with anyone.", purpose);
        }

        Map<String, Object> r = new LinkedHashMap<>();
        r.put("phone", phone);
        r.put("expiresInSeconds", CODE_TTL_SECONDS);
        r.put("resendInSeconds", RESEND_COOLDOWN_SECONDS);
        r.put("resendsLeft", exempt ? MAX_RESENDS : Math.max(0, MAX_RESENDS - st.sends()));
        if (exposeCode) r.put("devCode", code);
        return r;
    }

    /** Codes sent to this phone since its last successful sign-in, within the block window. */
    record Streak(int sends, Instant last) {}

    Streak streak(String phone, Instant now) {
        var recent = new java.util.ArrayList<>(challenges.findByPhoneAndCreatedAtAfter(phone, now.minus(Duration.ofHours(BLOCK_HOURS))));
        recent.sort(java.util.Comparator.comparing(OtpChallenge::getCreatedAt));
        int n = 0;
        Instant last = null;
        for (OtpChallenge c : recent) {
            if (c.isConsumed()) { n = 0; last = null; continue; }
            n++;
            last = c.getCreatedAt();
        }
        return new Streak(n, last);
    }

    private static ApiException blocked(long waitSeconds) {
        long mins = Math.max(1, (waitSeconds + 59) / 60);
        String when = mins >= 60 ? (mins / 60) + " h " + (mins % 60) + " min" : mins + " min";
        return new ApiException(HttpStatus.TOO_MANY_REQUESTS, "OTP_BLOCKED",
                "Too many codes for this number. For your safety it's blocked for " + BLOCK_HOURS
                        + " hours. Try again in " + when + ".",
                Map.of("retryAfterSeconds", Math.max(1, waitSeconds)));
    }

    /**
     * Verifies and consumes the latest code for this phone and purpose, or throws a specific, recoverable error.
     * Attempts are claimed with an atomic conditional UPDATE before the code is compared, so parallel guesses
     * can't exceed MAX_ATTEMPTS, and consumption is atomic so a code can be used once.
     */
    @Transactional(noRollbackFor = ApiException.class)
    public OtpChallenge verify(String phone, String purpose, String code) {
        Streak st = streak(phone, Instant.now());
        if (st.sends() > MAX_RESENDS && !(usesFixedCode(phone) && sms.isLive())) {
            // The last allowed code can still be used until it expires; after that the block applies.
            OtpChallenge latest = challenges.findFirstByPhoneAndPurposeOrderByCreatedAtDesc(phone, purpose).orElse(null);
            if (latest == null || latest.getExpiresAt().isBefore(Instant.now()) || latest.getAttempts() >= MAX_ATTEMPTS) {
                throw blocked(Duration.between(Instant.now(), st.last().plus(Duration.ofHours(BLOCK_HOURS))).toSeconds());
            }
        }
        OtpChallenge c = challenges.findFirstByPhoneAndPurposeOrderByCreatedAtDesc(phone, purpose)
                .filter(x -> !x.isConsumed())
                .orElseThrow(() -> ApiException.bad("OTP_EXPIRED", "This code has expired. Request a new one."));
        if (c.getExpiresAt().isBefore(Instant.now())) {
            throw ApiException.bad("OTP_EXPIRED", "This code has expired. Request a new one.");
        }
        if (challenges.claimAttempt(c.getId(), MAX_ATTEMPTS) == 0) {
            throw new ApiException(HttpStatus.TOO_MANY_REQUESTS, "THROTTLED",
                    "Too many incorrect attempts. Request a new code.");
        }
        int used = challenges.attemptsOf(c.getId());
        if (code == null || !Hashing.sha256(phone + ":" + code.trim()).equals(c.getCodeHash())) {
            int left = MAX_ATTEMPTS - used;
            throw new ApiException(HttpStatus.BAD_REQUEST, "OTP_INCORRECT",
                    left > 0 ? "That code isn't right. " + left + " attempts left." : "Too many incorrect attempts. Request a new code.",
                    Map.of("attemptsLeft", Math.max(0, left)));
        }
        if (challenges.consume(c.getId()) == 0) {
            throw ApiException.bad("OTP_EXPIRED", "This code was already used. Request a new one.");
        }
        return challenges.findById(c.getId()).orElseThrow();
    }
}
