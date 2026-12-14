package np.groupexpenses.explore;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import lombok.extern.slf4j.Slf4j;
import org.springframework.stereotype.Component;

import java.net.URI;
import java.net.URLEncoder;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.LinkedHashMap;
import java.util.Locale;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;

/**
 * Free photos for the where-to-go ideas, from Wikipedia and Wikimedia Commons (no Google charge).
 * We keep only the image link and its credit; the phone loads the picture from Wikimedia, and the card shows
 * the author and licence as the Commons licences ask.
 */
@Slf4j
@Component
public class WikiPhotos {
    private static final String API = "https://en.wikipedia.org/w/api.php";
    private static final String AGENT = "JhamgatApp/1.0 (https://jhamgat.com)";
    private final ObjectMapper json;
    private final HttpClient http = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(6)).followRedirects(HttpClient.Redirect.NORMAL).build();
    /** query → {url, credit}; an empty map when Wikipedia has no picture. */
    private final Map<String, Map<String, String>> cache = new ConcurrentHashMap<>();

    public WikiPhotos(ObjectMapper json) { this.json = json; }

    /** {url, credit} for a place or topic, or null. */
    public Map<String, String> photo(String query, int width) {
        String key = query.trim().toLowerCase(Locale.ROOT) + "|" + width;
        Map<String, String> hit = cache.get(key);
        if (hit != null) return hit.isEmpty() ? null : hit;
        Map<String, String> found;
        try {
            found = lookup(query.trim(), width);
        } catch (Exception e) {
            log.warn("Wikipedia photo for '{}' failed: {}", query, e.toString());
            return null; // not cached: try again next time
        }
        if (cache.size() > 5000) cache.clear();
        cache.put(key, found == null ? Map.of() : found);
        return found;
    }

    private Map<String, String> lookup(String query, int width) throws Exception {
        JsonNode pages = get(API + "?action=query&format=json&formatversion=2&generator=search&gsrlimit=1&gsrnamespace=0"
                + "&prop=pageimages&piprop=thumbnail%7Cname&pithumbsize=" + width + "&gsrsearch=" + enc(query)).path("query").path("pages");
        if (!pages.isArray() || pages.isEmpty()) return null;
        JsonNode page = pages.get(0);
        String url = page.path("thumbnail").path("source").asText(null);
        String file = page.path("pageimage").asText(null);
        if (url == null || file == null) return null;
        // Author and licence of the picture (Commons metadata).
        String credit = "Wikimedia Commons";
        try {
            JsonNode info = get(API + "?action=query&format=json&formatversion=2&prop=imageinfo&iiprop=extmetadata&titles=" + enc("File:" + file))
                    .path("query").path("pages").path(0).path("imageinfo").path(0).path("extmetadata");
            String artist = strip(info.path("Artist").path("value").asText(""));
            String licence = info.path("LicenseShortName").path("value").asText("");
            if (!artist.isBlank() || !licence.isBlank()) {
                credit = (artist.isBlank() ? "Wikimedia Commons" : artist) + (licence.isBlank() ? "" : " · " + licence);
            }
        } catch (Exception ignored) {
            // keep the plain credit
        }
        if (credit.length() > 80) credit = credit.substring(0, 79) + "…";
        Map<String, String> out = new LinkedHashMap<>();
        out.put("url", url);
        out.put("credit", credit);
        return out;
    }

    private JsonNode get(String url) throws Exception {
        HttpResponse<String> res = http.send(HttpRequest.newBuilder(URI.create(url)).timeout(Duration.ofSeconds(8))
                .header("User-Agent", AGENT).GET().build(), HttpResponse.BodyHandlers.ofString());
        if (res.statusCode() / 100 != 2) throw new IllegalStateException("HTTP " + res.statusCode());
        return json.readTree(res.body());
    }

    private static String enc(String s) { return URLEncoder.encode(s, StandardCharsets.UTF_8); }

    /** Artist names come as HTML: keep just the words. */
    static String strip(String html) {
        return html.replaceAll("<[^>]*>", " ").replaceAll("&[a-z#0-9]+;", " ").replaceAll("\\s+", " ").trim();
    }
}
