package np.groupexpenses.admin;

import np.groupexpenses.common.Money;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

import java.time.Duration;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneId;
import java.time.format.DateTimeFormatter;

/** Formatting for admin templates, used as {@code ${@fmt.money(x)}}. Times are shown in the admin time zone. */
@Component("fmt")
public class AdminFormat {
    private final ZoneId zone;
    private final DateTimeFormatter dateTime = DateTimeFormatter.ofPattern("d MMM yyyy, HH:mm");
    private final DateTimeFormatter date = DateTimeFormatter.ofPattern("d MMM yyyy");
    private final DateTimeFormatter day = DateTimeFormatter.ofPattern("d MMM");

    public AdminFormat(@Value("${app.admin.zone:Asia/Kathmandu}") String zone) {
        this.zone = ZoneId.of(zone);
    }

    public ZoneId zone() { return zone; }

    public String money(Long paisa) { return paisa == null ? "–" : Money.format(paisa); }

    public String time(Instant t) { return t == null ? "–" : dateTime.format(t.atZone(zone)); }

    public String date(Instant t) { return t == null ? "–" : date.format(t.atZone(zone)); }

    public String date(LocalDate d) { return d == null ? "–" : date.format(d); }

    public String day(LocalDate d) { return d == null ? "" : day.format(d); }

    public String ago(Instant t) {
        if (t == null) return "never";
        Duration d = Duration.between(t, Instant.now());
        if (d.isNegative() || d.toMinutes() < 1) return "just now";
        if (d.toMinutes() < 60) return d.toMinutes() + " min ago";
        if (d.toHours() < 24) return d.toHours() + " h ago";
        if (d.toDays() < 30) return d.toDays() + " d ago";
        return date(t);
    }

    /** "IN_PROGRESS" → "In progress". */
    public String label(Object value) {
        if (value == null) return "–";
        String s = value.toString().replace('_', ' ').toLowerCase();
        s = s.isEmpty() ? s : Character.toUpperCase(s.charAt(0)) + s.substring(1);
        return s.replaceAll("\\b(?i:qr)\\b", "QR").replaceAll("\\b(?i:sms)\\b", "SMS").replaceAll("\\b(?i:otp)\\b", "OTP");
    }

    /** Badge colour class for a status value. */
    public String tone(Object value) {
        if (value == null) return "muted";
        return switch (value.toString()) {
            case "CONFIRMED", "POSTED", "ADJUSTED", "RESOLVED", "ACTION_TAKEN", "ACTIVE", "SENT", "SETTLED", "APPLIED", "CLOSED" -> "ok";
            case "AWAITING_CONFIRMATION", "AWAITING_PAYER_APPROVAL", "RECEIVED", "OPEN", "IN_PROGRESS", "REVIEWING",
                 "WAITING_ON_USER", "PENDING", "LOGGED", "NEEDS_REVIEW", "PLANNED", "SETTLING", "PARTIALLY_SETTLED" -> "wait";
            case "NOT_RECEIVED", "AMOUNT_DIFFERS", "PAYER_DECLINED", "FAILED", "SUSPENDED", "UNPAID", "REJECTED" -> "bad";
            default -> "muted";
        };
    }

    public String percent(long part, long whole) {
        if (whole <= 0) return "–";
        return Math.round(part * 100.0 / whole) + "%";
    }

    public String bytes(long n) {
        if (n < 1024) return n + " B";
        if (n < 1024 * 1024) return String.format("%.1f KB", n / 1024.0);
        if (n < 1024L * 1024 * 1024) return String.format("%.1f MB", n / (1024.0 * 1024));
        return String.format("%.2f GB", n / (1024.0 * 1024 * 1024));
    }

    /** Payment details are shown masked in lists: "•••• 4321". */
    public String mask(String account) {
        if (account == null || account.isBlank()) return "–";
        String a = account.trim();
        return a.length() <= 4 ? "••••" : "•••• " + a.substring(a.length() - 4);
    }
}
