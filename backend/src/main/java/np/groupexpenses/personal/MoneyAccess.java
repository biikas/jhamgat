package np.groupexpenses.personal;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.common.ApiException;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Component;

import java.time.*;
import java.util.Optional;

import static np.groupexpenses.personal.PersonalEntities.*;

/** Owner scoping, the feature switch and input rules shared by every My Money operation. */
@Component
@RequiredArgsConstructor
public class MoneyAccess {
    /** NPR 99,99,99,99,999.99: far above any personal amount, far below long overflow when summed. */
    public static final long MAX_AMOUNT = 9_999_999_999_999L;

    private final ProfileRepository profiles;
    private final AccountRepository accounts;
    private final TxnRepository txns;

    /** Rollback switch: when off, nothing new can be written, but people can still read and export. */
    @Value("${app.money.writes-enabled:true}")
    private boolean writesEnabled;

    public Optional<Profile> profile(Long owner) {
        return profiles.findById(owner);
    }

    public Profile requireEnabled(Long owner) {
        return profiles.findById(owner).orElseThrow(() -> new ApiException(HttpStatus.CONFLICT, "MONEY_NOT_ENABLED",
                "Turn on My Money first. It's private to you and optional."));
    }

    public void requireWritable() {
        if (!writesEnabled) {
            throw new ApiException(HttpStatus.SERVICE_UNAVAILABLE, "MONEY_PAUSED",
                    "My Money is paused for maintenance. Your records are safe and still readable; try again later.");
        }
    }

    public boolean writesEnabled() { return writesEnabled; }

    public Account account(Long owner, Long id) {
        if (id == null) throw ApiException.bad("ACCOUNT_REQUIRED", "Choose an account.");
        return accounts.findByIdAndOwnerId(id, owner).orElseThrow(() -> ApiException.notFound("Account"));
    }

    public Txn txn(Long owner, Long id) {
        return txns.findByIdAndOwnerId(id, owner).orElseThrow(() -> ApiException.notFound("Transaction"));
    }

    public ZoneId zone(Long owner) {
        return profile(owner).map(p -> safeZone(p.getTimezone())).orElse(ZoneId.of("Asia/Kathmandu"));
    }

    public static ZoneId safeZone(String tz) {
        try {
            return tz == null ? ZoneId.of("Asia/Kathmandu") : ZoneId.of(tz);
        } catch (DateTimeException e) {
            return ZoneId.of("Asia/Kathmandu");
        }
    }

    /** When reports and linking tasks begin: local midnight of the reporting start date. */
    public Instant startOf(Profile p) {
        return p.getReportingStartDate().atStartOfDay(safeZone(p.getTimezone())).toInstant();
    }

    // ------------------------------------------------------------------ input rules

    public static long amount(Long minor) {
        if (minor == null || minor <= 0) throw ApiException.bad("AMOUNT_REQUIRED", "Enter an amount greater than zero.");
        if (minor > MAX_AMOUNT) throw ApiException.bad("AMOUNT_TOO_LARGE", "That amount is too large.");
        return minor;
    }

    public static long signedAmount(Long minor) {
        if (minor == null) throw ApiException.bad("AMOUNT_REQUIRED", "Enter an amount.");
        if (Math.abs(minor) > MAX_AMOUNT) throw ApiException.bad("AMOUNT_TOO_LARGE", "That amount is too large.");
        return minor;
    }

    public static void currency(String c) {
        if (c != null && !c.isBlank() && !"NPR".equalsIgnoreCase(c)) {
            throw ApiException.bad("CURRENCY_UNSUPPORTED", "Only Nepali rupees (NPR) are supported for now.");
        }
    }

    /**
     * Past or now; defaults to the server's now. A phone whose clock runs ahead (up to a day) means "now",
     * so a wrong phone clock never blocks a record; further ahead is a real mistake.
     */
    public static Instant when(Instant at) {
        Instant now = Instant.now();
        if (at == null) return now;
        if (at.isAfter(now.plus(java.time.Duration.ofDays(1)))) throw ApiException.bad("DATE_IN_FUTURE", "That date is in the future. Record money once it has moved.");
        if (at.isAfter(now)) return now;
        if (at.isBefore(Instant.parse("2000-01-01T00:00:00Z"))) throw ApiException.bad("DATE_INVALID", "Check the date.");
        return at;
    }

    public static String text(String s, int max) {
        if (s == null || s.isBlank()) return null;
        String t = s.trim();
        return t.length() > max ? t.substring(0, max) : t;
    }

    public static void requestId(String id) {
        if (id == null || id.isBlank() || id.length() > 64) throw ApiException.bad("VALIDATION", "Missing request id.");
    }

    public static ApiException stale(String what) {
        return ApiException.conflict("STALE", what + " changed while you were looking at it. Refresh to see the latest before acting.");
    }
}
