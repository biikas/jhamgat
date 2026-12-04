package np.groupexpenses.sms;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import lombok.extern.slf4j.Slf4j;
import np.groupexpenses.common.ApiException;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Primary;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Component;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.TransactionDefinition;
import org.springframework.transaction.support.TransactionTemplate;

import java.net.URI;
import java.net.URLEncoder;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.stream.Collectors;

/**
 * Sends text messages through Sparrow SMS (https://api.sparrowsms.com/v2/sms/). The token is created in the
 * Sparrow dashboard and only works from the whitelisted server IP. Without a token (local/dev) messages are only
 * written to sms_log, as before. One-time codes are masked in sms_log once real delivery is on, so admins can't
 * read live sign-in codes.
 */
@Slf4j
@Primary
@Component
public class SparrowSmsSender implements SmsSender {
    private final SmsLogRepository logs;
    private final TransactionTemplate newTx;
    private final ObjectMapper json = new ObjectMapper();
    private final HttpClient http = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(5)).build();

    @Value("${app.sms.sparrow.token:}")
    private String token;
    @Value("${app.sms.sparrow.from:TheAlert}")
    private String from;
    @Value("${app.sms.sparrow.url:https://api.sparrowsms.com/v2}")
    private String baseUrl;

    public SparrowSmsSender(SmsLogRepository logs, PlatformTransactionManager tm) {
        this.logs = logs;
        this.newTx = new TransactionTemplate(tm);
        this.newTx.setPropagationBehavior(TransactionDefinition.PROPAGATION_REQUIRES_NEW);
    }

    @Override
    public boolean isLive() { return token != null && !token.isBlank(); }

    @Override
    public void send(String phone, String message, String purpose) {
        if (!isLive()) {
            record(List.of(phone), message, purpose, "LOG_ONLY", "LOGGED", null, null);
            log.info("SMS logged (not sent) to {} for {}", phone, purpose);
            return;
        }
        String stored = maskCodes(message, purpose);
        Result r = post(List.of(localNumber(phone)), message);
        if (r.ok()) {
            record(List.of(phone), stored, purpose, "SPARROW", "SENT", r.reference(), null);
            log.info("SMS sent via Sparrow to {} for {} (ref {})", phone, purpose, r.reference());
            return;
        }
        record(List.of(phone), stored, purpose, "SPARROW", "FAILED", null, r.error());
        log.warn("Sparrow SMS to {} for {} failed: {}", phone, purpose, r.error());
        throw new ApiException(HttpStatus.SERVICE_UNAVAILABLE, "SMS_FAILED",
                "We couldn't send the code by SMS right now. Please try again in a minute.");
    }

    /** Outcome of a bulk send. */
    public record BatchResult(int sent, int failed, double credits, String firstError) {}

    /**
     * Sends one text to many numbers (E.164 or 10-digit), 100 per Sparrow request, logging one sms_log row per
     * number. Never throws for provider errors; failures are counted and logged instead.
     */
    public BatchResult sendBatch(List<String> phones, String message, String purpose) {
        if (!isLive()) {
            record(phones, message, purpose, "LOG_ONLY", "LOGGED", null, null);
            return new BatchResult(0, 0, 0, "Sparrow SMS is not configured, so nothing was sent (logged only).");
        }
        int sent = 0, failed = 0;
        double credits = 0;
        String firstError = null;
        for (int i = 0; i < phones.size(); i += BATCH) {
            List<String> chunk = phones.subList(i, Math.min(phones.size(), i + BATCH));
            Result r = post(chunk.stream().map(SparrowSmsSender::localNumber).toList(), message);
            if (r.ok()) {
                sent += chunk.size();
                credits += r.credits();
                record(chunk, message, purpose, "SPARROW", "SENT", r.reference(), null);
            } else {
                failed += chunk.size();
                if (firstError == null) firstError = r.error();
                record(chunk, message, purpose, "SPARROW", "FAILED", null, r.error());
                log.warn("Sparrow bulk chunk of {} failed: {}", chunk.size(), r.error());
            }
        }
        return new BatchResult(sent, failed, credits, firstError);
    }

    private static final int BATCH = 100;

    private record Result(boolean ok, String reference, double credits, String error) {}

    private Result post(List<String> to, String message) {
        try {
            HttpResponse<String> res = http.send(HttpRequest.newBuilder(URI.create(baseUrl + "/sms/"))
                    .timeout(Duration.ofSeconds(20))
                    .header("Content-Type", "application/x-www-form-urlencoded")
                    .POST(HttpRequest.BodyPublishers.ofString(form(Map.of(
                            "token", token, "from", from, "to", String.join(",", to), "text", message))))
                    .build(), HttpResponse.BodyHandlers.ofString());
            JsonNode body = parse(res.body());
            int code = body.path("response_code").asInt(res.statusCode());
            if (res.statusCode() == 200 && code == 200) {
                return new Result(true, body.path("message_id").asText(null), body.path("credit_consumed").asDouble(0), null);
            }
            String err = "HTTP " + res.statusCode() + " code " + code + ": " + body.path("response").asText(res.body());
            return new Result(false, null, 0, err.length() > 480 ? err.substring(0, 480) : err);
        } catch (Exception e) {
            if (e instanceof InterruptedException) Thread.currentThread().interrupt();
            return new Result(false, null, 0, e.getClass().getSimpleName() + ": " + e.getMessage());
        }
    }

    /** Sign-in codes are hidden in sms_log so admins can't read them; admin-written messages are kept as written. */
    private static String maskCodes(String message, String purpose) {
        return purpose != null && purpose.startsWith("ADMIN") ? message : message.replaceAll("\\b\\d{4,8}\\b", "••••••");
    }

    /** Remaining SMS credits, or null when Sparrow isn't configured or unreachable. */
    public Map<String, Object> credit() {
        if (!isLive()) return null;
        try {
            HttpResponse<String> res = http.send(HttpRequest.newBuilder(URI.create(baseUrl + "/credit/?token="
                    + URLEncoder.encode(token, StandardCharsets.UTF_8))).timeout(Duration.ofSeconds(8)).GET().build(),
                    HttpResponse.BodyHandlers.ofString());
            JsonNode b = parse(res.body());
            Map<String, Object> r = new LinkedHashMap<>();
            r.put("ok", res.statusCode() == 200 && b.path("response_code").asInt() == 200);
            r.put("credits", b.path("credits_available").asText(null));
            r.put("consumed", b.path("credits_consumed").asText(null));
            r.put("message", b.path("response").asText(null));
            return r;
        } catch (Exception e) {
            if (e instanceof InterruptedException) Thread.currentThread().interrupt();
            return Map.of("ok", false, "message", e.getClass().getSimpleName());
        }
    }

    /** Written in its own transaction so a failed send is still logged when the caller rolls back. */
    private void record(List<String> phones, String message, String purpose, String provider, String status, String ref, String error) {
        String msg = message.length() > 500 ? message.substring(0, 500) : message;
        String r = ref == null ? null : ref.substring(0, Math.min(100, ref.length()));
        String err = error == null ? null : error.substring(0, Math.min(500, error.length()));
        Instant now = Instant.now();
        newTx.executeWithoutResult(s -> {
            List<SmsLog> rows = new ArrayList<>(phones.size());
            for (String phone : phones) {
                SmsLog row = new SmsLog();
                row.setPhone(phone);
                row.setMessage(msg);
                row.setPurpose(purpose);
                row.setProvider(provider);
                row.setStatus(status);
                row.setProviderReference(r);
                row.setError(err);
                if ("SENT".equals(status)) row.setSentAt(now);
                rows.add(row);
            }
            logs.saveAll(rows);
        });
    }

    /** +9779812345678 → 9812345678 (Sparrow wants the 10-digit Nepali number). */
    static String localNumber(String phone) {
        String d = phone.replaceAll("[^0-9]", "");
        return d.startsWith("977") && d.length() == 13 ? d.substring(3) : d;
    }

    private JsonNode parse(String s) {
        try { return json.readTree(s == null || s.isBlank() ? "{}" : s); }
        catch (Exception e) { return json.createObjectNode(); }
    }

    private static String form(Map<String, String> m) {
        return m.entrySet().stream().map(e -> URLEncoder.encode(e.getKey(), StandardCharsets.UTF_8) + "="
                + URLEncoder.encode(e.getValue(), StandardCharsets.UTF_8)).collect(Collectors.joining("&"));
    }
}
