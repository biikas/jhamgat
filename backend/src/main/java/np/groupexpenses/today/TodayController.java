package np.groupexpenses.today;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import lombok.extern.slf4j.Slf4j;
import np.groupexpenses.common.Auth;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneId;
import java.util.*;

/**
 * "Aaja" card on Today on Jhamgat: today's exchange rates from Nepal Rastra Bank (the official daily rates, free
 * and public). Asked at most once an hour for everyone; when NRB can't be reached the last rates are kept.
 */
@Slf4j
@RestController
@RequestMapping("/api/today")
public class TodayController {
    private static final ZoneId NEPAL = ZoneId.of("Asia/Kathmandu");
    private static final String API = "https://www.nrb.org.np/api/forex/v1/rates?page=1&per_page=10&from=%s&to=%s";
    /** The currencies people in Nepal ask about most (remittance countries first), in display order. */
    static final List<String> ORDER = List.of("USD", "INR", "QAR", "SAR", "AED", "MYR", "KRW", "JPY", "AUD", "GBP", "EUR", "KWD", "CAD", "CNY");
    private final ObjectMapper json;
    private final HttpClient http = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(6)).followRedirects(HttpClient.Redirect.NORMAL).build();
    private volatile Map<String, Object> cached;
    private volatile Instant cachedAt = Instant.EPOCH;

    public TodayController(ObjectMapper json) { this.json = json; }

    @GetMapping("/rates")
    public Map<String, Object> rates(@Auth Long me) {
        if (cached != null && cachedAt.isAfter(Instant.now().minus(Duration.ofHours(1)))) return cached;
        synchronized (this) {
            if (cached != null && cachedAt.isAfter(Instant.now().minus(Duration.ofHours(1)))) return cached;
            try {
                LocalDate today = LocalDate.now(NEPAL);
                HttpResponse<String> res = http.send(HttpRequest.newBuilder(URI.create(String.format(API, today.minusDays(5), today)))
                        .timeout(Duration.ofSeconds(10)).header("User-Agent", "JhamgatApp/1.0 (https://jhamgat.com)").GET().build(),
                        HttpResponse.BodyHandlers.ofString());
                if (res.statusCode() / 100 != 2) throw new IllegalStateException("HTTP " + res.statusCode());
                Map<String, Object> v = parse(json.readTree(res.body()));
                if (v != null) {
                    cached = v;
                    cachedAt = Instant.now();
                }
            } catch (Exception e) {
                log.info("NRB rates unavailable: {}", e.toString());
                cachedAt = Instant.now().minus(Duration.ofMinutes(50)); // try again in about 10 minutes
            }
        }
        return cached == null ? Map.of("rates", List.of()) : cached;
    }

    /** The latest day in NRB's answer → {date, rates: [{code, name, unit, buy, sell}]}. */
    static Map<String, Object> parse(JsonNode root) {
        JsonNode days = root.path("data").path("payload");
        if (!days.isArray() || days.isEmpty()) return null;
        JsonNode latest = null;
        for (JsonNode d : days) if (latest == null || d.path("date").asText().compareTo(latest.path("date").asText()) > 0) latest = d;
        Map<String, Map<String, Object>> by = new HashMap<>();
        for (JsonNode r : latest.path("rates")) {
            String code = r.path("currency").path("iso3").asText();
            if (!ORDER.contains(code)) continue;
            Map<String, Object> m = new LinkedHashMap<>();
            m.put("code", code);
            m.put("name", r.path("currency").path("name").asText());
            m.put("unit", r.path("currency").path("unit").asInt(1));
            m.put("buy", r.path("buy").asDouble());
            m.put("sell", r.path("sell").asDouble());
            by.put(code, m);
        }
        if (by.isEmpty()) return null;
        List<Map<String, Object>> list = new ArrayList<>();
        for (String c : ORDER) if (by.containsKey(c)) list.add(by.get(c));
        Map<String, Object> out = new LinkedHashMap<>();
        out.put("date", latest.path("date").asText());
        out.put("source", "Nepal Rastra Bank");
        out.put("rates", list);
        return out;
    }
}
