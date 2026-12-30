package np.groupexpenses.chat;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.common.Auth;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;

import java.net.URI;
import java.net.URLEncoder;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.*;
import java.util.concurrent.ConcurrentHashMap;
import java.util.regex.Pattern;

/**
 * GIFs for chat. Jhamgat's own animated emoji library is static files (/jhamgat-media/gifs/catalog.json).
 * Search goes through this server to Tenor, so the API key stays here and Tenor never sees who is searching
 * (only the GIF images themselves load from media.tenor.com, as in WhatsApp). Off until a key is set.
 */
@RestController
@RequestMapping("/api/gifs")
public class GifController {
    private static final Pattern NOTO = Pattern.compile("noto/[0-9a-f_]{2,48}");
    private static final Pattern TENOR = Pattern.compile("https://media\\.tenor\\.com/[A-Za-z0-9_\\-]{4,80}/[A-Za-z0-9_\\-.]{1,120}\\.gif");
    /** Klipy and GIPHY media, as their APIs return it (animated GIF or WebP images only, never video). */
    private static final Pattern KLIPY = Pattern.compile("https://static[0-9]?\\.klipy\\.(com|co)/[A-Za-z0-9_\\-./]{4,300}\\.(gif|webp)");
    private static final Pattern GIPHY = Pattern.compile("https://(media[0-9]?|i)\\.giphy\\.com/[A-Za-z0-9_\\-./]{4,300}\\.(gif|webp)(\\?[A-Za-z0-9_\\-=&.]{0,200})?");
    private static final Duration CACHE = Duration.ofMinutes(15);

    private final String key;
    private final HttpClient http = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(5)).build();
    private final ObjectMapper json = new ObjectMapper();
    private final Map<String, Object[]> cache = new ConcurrentHashMap<>();
    private final Map<Long, long[]> perUser = new ConcurrentHashMap<>();

    /** GIF search runs in each person's own app (Klipy requires requests to come from the user's client). */
    private final String provider, clientKey, clientBase;

    public GifController(@Value("${app.gifs.tenor-key:}") String key,
                         @Value("${app.gifs.klipy-key:${KLIPY_API_KEY:}}") String klipyKey,
                         @Value("${app.gifs.giphy-key:${GIPHY_API_KEY:}}") String giphyKey,
                         @Value("${app.gifs.base:}") String base) {
        this.key = key == null ? "" : key.trim();
        String k = klipyKey == null ? "" : klipyKey.trim(), g = giphyKey == null ? "" : giphyKey.trim();
        this.provider = !k.isEmpty() ? "klipy" : !g.isEmpty() ? "giphy" : "";
        this.clientKey = !k.isEmpty() ? k : g;
        this.clientBase = base == null || base.isBlank() ? (provider.equals("klipy") ? "https://api.klipy.com" : "https://api.giphy.com") : base.trim();
    }

    /** Which GIF service the apps should search, with its client key (a public, per-app key, like a Maps key). */
    @GetMapping("/config")
    public Map<String, Object> config(@Auth Long userId) {
        if (provider.isEmpty()) return Map.of("provider", "");
        return Map.of("provider", provider, "key", clientKey, "base", clientBase);
    }

    /** What a chat message may carry as a GIF: our library, or a Tenor, Klipy or GIPHY image URL (nothing else is ever loaded). */
    public static boolean valid(String gif) {
        return gif.length() <= 512 && !gif.contains("..") && (NOTO.matcher(gif).matches() || TENOR.matcher(gif).matches()
                || KLIPY.matcher(gif).matches() || GIPHY.matcher(gif).matches());
    }

    @GetMapping("/search")
    public Map<String, Object> search(@Auth Long userId, @RequestParam(required = false) String q) {
        if (key.isEmpty()) return Map.of("enabled", false, "results", List.of());
        String term = q == null ? "" : q.trim();
        if (term.length() > 50) term = term.substring(0, 50);
        throttle(userId);
        String cacheKey = term.toLowerCase(Locale.ROOT);
        Object[] hit = cache.get(cacheKey);
        if (hit != null && (long) hit[0] > System.currentTimeMillis()) return Map.of("enabled", true, "results", hit[1]);
        String url = (term.isEmpty() ? "https://tenor.googleapis.com/v2/featured?" : "https://tenor.googleapis.com/v2/search?q=" + URLEncoder.encode(term, StandardCharsets.UTF_8) + "&")
                + "key=" + key + "&client_key=jhamgat&limit=40&contentfilter=medium&media_filter=tinygif,nanogif&locale=en_NP&country=NP";
        try {
            HttpResponse<String> r = http.send(HttpRequest.newBuilder(URI.create(url)).timeout(Duration.ofSeconds(8)).GET().build(),
                    HttpResponse.BodyHandlers.ofString());
            if (r.statusCode() != 200) throw new IllegalStateException("tenor " + r.statusCode());
            List<Map<String, Object>> out = new ArrayList<>();
            for (JsonNode n : json.readTree(r.body()).path("results")) {
                JsonNode tiny = n.path("media_formats").path("tinygif"), nano = n.path("media_formats").path("nanogif");
                String gif = tiny.path("url").asText("");
                if (!TENOR.matcher(gif).matches()) continue;
                Map<String, Object> v = new LinkedHashMap<>();
                v.put("gif", gif);
                v.put("preview", TENOR.matcher(nano.path("url").asText("")).matches() ? nano.path("url").asText() : gif);
                v.put("w", tiny.path("dims").path(0).asInt(220));
                v.put("h", tiny.path("dims").path(1).asInt(220));
                v.put("title", n.path("content_description").asText(""));
                out.add(v);
            }
            if (cache.size() > 2000) cache.clear();
            cache.put(cacheKey, new Object[]{System.currentTimeMillis() + CACHE.toMillis(), out});
            return Map.of("enabled", true, "results", out);
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            throw new ApiException(HttpStatus.SERVICE_UNAVAILABLE, "GIFS_DOWN", "GIF search isn't working right now.");
        } catch (Exception e) {
            throw new ApiException(HttpStatus.SERVICE_UNAVAILABLE, "GIFS_DOWN", "GIF search isn't working right now.");
        }
    }

    /** 60 searches a minute per person is plenty for typing-as-you-search. */
    private void throttle(Long userId) {
        long minute = System.currentTimeMillis() / 60_000;
        long[] w = perUser.computeIfAbsent(userId, k -> new long[]{minute, 0});
        synchronized (w) {
            if (w[0] != minute) { w[0] = minute; w[1] = 0; }
            if (++w[1] > 60) throw new ApiException(HttpStatus.TOO_MANY_REQUESTS, "SLOW_DOWN", "Slow down a little and try again.");
        }
        if (perUser.size() > 10000) perUser.clear();
    }
}
