package np.groupexpenses.explore;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import lombok.extern.slf4j.Slf4j;
import org.springframework.stereotype.Component;

import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Duration;
import java.time.Instant;
import java.time.ZonedDateTime;
import java.time.ZoneOffset;
import java.util.LinkedHashMap;
import java.util.Locale;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;

/**
 * The weather right now where you are, for the Explore header (rain falls on the picture when it rains there).
 * Data from MET Norway (api.met.no, free for apps including commercial ones, credit "MET Norway" shown).
 * Only a rounded location leaves our server (about 5 km), and each area is asked at most every 20 minutes:
 * everyone nearby shares one answer.
 */
@Slf4j
@Component
public class Weather {
    private static final String API = "https://api.met.no/weatherapi/locationforecast/2.0/compact";
    private static final String AGENT = "JhamgatApp/1.0 (https://jhamgat.com)";
    private static final Duration KEEP = Duration.ofMinutes(20);
    private final ObjectMapper json;
    private final HttpClient http = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(5)).followRedirects(HttpClient.Redirect.NORMAL).build();
    private final Map<String, Cached> cache = new ConcurrentHashMap<>();

    record Cached(Map<String, Object> value, Instant at) {}

    public Weather(ObjectMapper json) { this.json = json; }

    /** {condition, day, tempC, label, credit}, or null when the weather can't be had right now. */
    public Map<String, Object> now(double lat, double lng) {
        if (Double.isNaN(lat) || Double.isNaN(lng) || Math.abs(lat) > 90 || Math.abs(lng) > 180) return null;
        // ~5 km grid: enough for the sky, not enough to say where someone is.
        double rl = Math.round(lat * 20) / 20.0, rg = Math.round(lng * 20) / 20.0;
        String key = String.format(Locale.ROOT, "%.2f,%.2f", rl, rg);
        Cached hit = cache.get(key);
        if (hit != null && hit.at().isAfter(Instant.now().minus(KEEP))) return hit.value();
        try {
            HttpResponse<String> res = http.send(HttpRequest.newBuilder(URI.create(String.format(Locale.ROOT, "%s?lat=%.2f&lon=%.2f", API, rl, rg)))
                    .timeout(Duration.ofSeconds(8)).header("User-Agent", AGENT).GET().build(), HttpResponse.BodyHandlers.ofString());
            if (res.statusCode() / 100 != 2) throw new IllegalStateException("HTTP " + res.statusCode());
            Map<String, Object> v = parse(json.readTree(res.body()), rg, Instant.now());
            if (v != null) {
                if (cache.size() > 5000) cache.clear();
                cache.put(key, new Cached(v, Instant.now()));
            }
            return v;
        } catch (Exception e) {
            log.info("Weather unavailable for {}: {}", key, e.toString());
            return hit == null ? null : hit.value(); // an older answer beats none
        }
    }

    /** The forecast step covering now, turned into what the picture needs. */
    static Map<String, Object> parse(JsonNode root, double lng, Instant now) {
        JsonNode series = root.path("properties").path("timeseries");
        if (!series.isArray() || series.isEmpty()) return null;
        JsonNode step = series.get(0);
        for (JsonNode s : series) {
            Instant t = Instant.parse(s.path("time").asText());
            if (t.isAfter(now)) break;
            step = s;
        }
        JsonNode data = step.path("data");
        String symbol = data.path("next_1_hours").path("summary").path("symbol_code").asText(
                data.path("next_6_hours").path("summary").path("symbol_code").asText(""));
        if (symbol.isBlank()) return null;
        double temp = data.path("instant").path("details").path("air_temperature").asDouble(Double.NaN);
        boolean day;
        if (symbol.endsWith("_day")) day = true;
        else if (symbol.endsWith("_night") || symbol.endsWith("_polartwilight")) day = false;
        else {
            // No hint in the symbol (cloudy, rain…): local solar time from longitude.
            double h = ZonedDateTime.ofInstant(now, ZoneOffset.UTC).getHour() + ZonedDateTime.ofInstant(now, ZoneOffset.UTC).getMinute() / 60.0 + lng / 15.0;
            h = ((h % 24) + 24) % 24;
            day = h >= 6.2 && h < 17.8;
        }
        String base = symbol.replaceAll("_(day|night|polartwilight)$", "");
        String condition = condition(base);
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("condition", condition);
        m.put("day", day);
        m.put("tempC", Double.isNaN(temp) ? null : (int) Math.round(temp));
        m.put("label", label(base));
        m.put("symbol", base);
        m.put("credit", "MET Norway");
        return m;
    }

    static String condition(String s) {
        if (s.contains("thunder")) return "THUNDER";
        if (s.contains("snow")) return "SNOW";
        if (s.contains("sleet") || s.contains("rain")) return "RAIN";
        if (s.equals("fog")) return "FOG";
        if (s.equals("cloudy")) return "CLOUDY";
        if (s.equals("partlycloudy") || s.equals("fair")) return "PARTLY";
        return "CLEAR";
    }

    static String label(String s) {
        return switch (s) {
            case "clearsky" -> "Clear";
            case "fair" -> "Mostly clear";
            case "partlycloudy" -> "Partly cloudy";
            case "cloudy" -> "Cloudy";
            case "fog" -> "Foggy";
            default -> {
                String t = s.replace("heavy", "heavy ").replace("light", "light ").replace("showers", " showers")
                        .replace("andthunder", " and thunder").replace("rain", "rain").replace("  ", " ").trim();
                yield Character.toUpperCase(t.charAt(0)) + t.substring(1);
            }
        };
    }
}
