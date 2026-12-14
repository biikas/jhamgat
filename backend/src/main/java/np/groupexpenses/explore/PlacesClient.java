package np.groupexpenses.explore;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ArrayNode;
import com.fasterxml.jackson.databind.node.ObjectNode;
import lombok.extern.slf4j.Slf4j;
import np.groupexpenses.common.ApiException;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Component;

import javax.crypto.Mac;
import javax.crypto.spec.SecretKeySpec;
import java.net.URI;
import java.net.URLEncoder;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.time.Instant;
import java.util.*;
import java.util.concurrent.ConcurrentHashMap;

/**
 * Google Places API (New). The only source of place data in Explore: nothing here is invented and nothing from Google
 * is stored except place IDs (Google's terms allow keeping those). Photos go through a signed, short-lived link on
 * our server so the Google key never reaches the app.
 */
@Slf4j
@Component
public class PlacesClient {
    static final String BASE = "https://places.googleapis.com/v1";

    static final String SEARCH_FIELDS = String.join(",",
            "places.id", "places.displayName", "places.shortFormattedAddress", "places.formattedAddress", "places.location",
            "places.rating", "places.userRatingCount", "places.priceLevel", "places.currentOpeningHours.openNow",
            "places.primaryType", "places.primaryTypeDisplayName", "places.photos", "places.googleMapsUri", "places.businessStatus");
    /** Used if Google ever rejects the richer list. */
    static final String SEARCH_FIELDS_MIN = "places.id,places.displayName,places.formattedAddress,places.location,places.rating,places.userRatingCount";

    static final String DETAIL_FIELDS = String.join(",",
            "id", "displayName", "formattedAddress", "shortFormattedAddress", "location", "rating", "userRatingCount", "priceLevel",
            "currentOpeningHours", "regularOpeningHours", "nationalPhoneNumber", "internationalPhoneNumber", "websiteUri",
            "googleMapsUri", "reviews", "photos", "editorialSummary", "primaryType", "primaryTypeDisplayName", "businessStatus",
            "delivery", "dineIn", "takeout", "reservable", "servesVegetarianFood", "outdoorSeating", "goodForGroups",
            "goodForChildren", "parkingOptions", "paymentOptions");
    static final String DETAIL_FIELDS_MIN = "id,displayName,formattedAddress,location,rating,userRatingCount,googleMapsUri,reviews,photos";

    static final List<String> PRICE_LEVELS = List.of("INEXPENSIVE", "MODERATE", "EXPENSIVE", "VERY_EXPENSIVE");

    private final ObjectMapper json;
    private final HttpClient http = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(8)).build();
    private final String key;
    private final String baseUrl;
    private final byte[] signingKey;
    /** photo name → (Google's own short-lived image URL, when it was fetched). */
    private final Map<String, Map.Entry<String, Instant>> photoCache = new ConcurrentHashMap<>();

    public PlacesClient(ObjectMapper json, @Value("${app.explore.google-key:}") String key,
                        @Value("${app.explore.places-url:" + BASE + "}") String baseUrl,
                        @Value("${app.explore.signing-secret:}") String secret,
                        @Value("${app.explore.photo-daily-cap:100}") int photoDailyCap) {
        this.photoDailyCap = photoDailyCap;
        this.json = json;
        this.key = key == null ? "" : key.trim();
        this.baseUrl = baseUrl;
        // Photo links are signed with a server secret; without one configured, a random per-start secret is fine
        // (links only live for a day anyway).
        this.signingKey = (secret == null || secret.isBlank() ? UUID.randomUUID() + "" + UUID.randomUUID() : secret)
                .getBytes(StandardCharsets.UTF_8);
    }

    public boolean enabled() { return !key.isEmpty(); }

    /** What a search asks Google for. */
    public record Search(String query, Double lat, Double lng, Double radiusKm, Boolean openNow, Double minRating,
                         List<String> priceLevels, String sort, int max) {}

    /** Google calls made since start (for the admin page). */
    private final java.util.concurrent.atomic.AtomicLong calls = new java.util.concurrent.atomic.AtomicLong();
    public long calls() { return calls.get(); }

    public List<Map<String, Object>> search(Search s) {
        requireKey();
        ObjectNode body = json.createObjectNode();
        body.put("textQuery", s.query());
        body.put("maxResultCount", Math.max(1, Math.min(20, s.max())));
        body.put("languageCode", "en");
        body.put("regionCode", "NP");
        if (s.lat() != null && s.lng() != null) {
            double radius = Math.max(500, Math.min(50_000, (s.radiusKm() == null ? 5 : s.radiusKm()) * 1000));
            ObjectNode circle = body.putObject("locationBias").putObject("circle");
            circle.putObject("center").put("latitude", s.lat()).put("longitude", s.lng());
            circle.put("radius", radius);
        }
        if (Boolean.TRUE.equals(s.openNow())) body.put("openNow", true);
        if (s.minRating() != null && s.minRating() > 0) body.put("minRating", Math.min(5.0, Math.round(s.minRating() * 2) / 2.0));
        if (s.priceLevels() != null && !s.priceLevels().isEmpty()) {
            ArrayNode levels = body.putArray("priceLevels");
            s.priceLevels().stream().map(String::toUpperCase).filter(PRICE_LEVELS::contains).forEach(p -> levels.add("PRICE_LEVEL_" + p));
        }
        JsonNode res;
        try {
            res = post("/places:searchText", body, SEARCH_FIELDS);
        } catch (FieldMaskRejected e) {
            res = post("/places:searchText", body, SEARCH_FIELDS_MIN);
        }
        List<Map<String, Object>> out = new ArrayList<>();
        for (JsonNode p : res.path("places")) {
            if ("CLOSED_PERMANENTLY".equals(p.path("businessStatus").asText())) continue;
            out.add(card(p, s.lat(), s.lng()));
        }
        if ("distance".equalsIgnoreCase(s.sort())) {
            out.sort(Comparator.comparingDouble(m -> m.get("distanceKm") == null ? 1e9 : ((Number) m.get("distanceKm")).doubleValue()));
        } else if ("rating".equalsIgnoreCase(s.sort())) {
            out.sort(Comparator.comparingDouble((Map<String, Object> m) -> score(m)).reversed());
        }
        return out;
    }

    /** Rating weighted by how many people rated it, so a 5.0 from 3 people doesn't beat a 4.6 from 2,000. */
    static double score(Map<String, Object> m) {
        double r = m.get("rating") == null ? 0 : ((Number) m.get("rating")).doubleValue();
        double n = m.get("ratingCount") == null ? 0 : ((Number) m.get("ratingCount")).doubleValue();
        return (r * n + 4.0 * 20) / (n + 20);
    }

    public Map<String, Object> details(String placeId, Double lat, Double lng) {
        requireKey();
        if (placeId == null || !placeId.matches("[A-Za-z0-9_-]{10,300}")) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "BAD_PLACE", "That place link isn't valid.");
        }
        JsonNode p;
        try {
            p = get("/places/" + placeId + "?languageCode=en&regionCode=NP", DETAIL_FIELDS);
        } catch (FieldMaskRejected e) {
            p = get("/places/" + placeId + "?languageCode=en&regionCode=NP", DETAIL_FIELDS_MIN);
        }
        Map<String, Object> m = card(p, lat, lng);
        put(m, "address", text(p, "formattedAddress"));
        put(m, "phone", text(p, "nationalPhoneNumber") != null ? text(p, "nationalPhoneNumber") : text(p, "internationalPhoneNumber"));
        put(m, "website", text(p, "websiteUri"));
        put(m, "summary", p.path("editorialSummary").path("text").asText(null));
        List<String> hours = new ArrayList<>();
        JsonNode oh = p.path("currentOpeningHours").path("weekdayDescriptions").size() > 0
                ? p.path("currentOpeningHours") : p.path("regularOpeningHours");
        for (JsonNode d : oh.path("weekdayDescriptions")) hours.add(d.asText());
        if (!hours.isEmpty()) m.put("hours", hours);
        List<String> features = new ArrayList<>();
        feature(p, features, "dineIn", "Dine-in");
        feature(p, features, "takeout", "Takeaway");
        feature(p, features, "delivery", "Delivery");
        feature(p, features, "reservable", "Takes bookings");
        feature(p, features, "servesVegetarianFood", "Vegetarian options");
        feature(p, features, "goodForGroups", "Good for groups");
        feature(p, features, "goodForChildren", "Good for children");
        feature(p, features, "outdoorSeating", "Outdoor seating");
        JsonNode parking = p.path("parkingOptions");
        if (parking.path("freeParkingLot").asBoolean() || parking.path("freeStreetParking").asBoolean() || parking.path("paidParkingLot").asBoolean()) {
            features.add("Parking");
        }
        if (p.path("paymentOptions").path("acceptsCreditCards").asBoolean()) features.add("Cards accepted");
        if (!features.isEmpty()) m.put("features", features);
        List<Map<String, Object>> reviews = new ArrayList<>();
        for (JsonNode r : p.path("reviews")) {
            Map<String, Object> rv = new LinkedHashMap<>();
            put(rv, "author", r.path("authorAttribution").path("displayName").asText(null));
            put(rv, "authorUri", r.path("authorAttribution").path("uri").asText(null));
            put(rv, "authorPhoto", r.path("authorAttribution").path("photoUri").asText(null));
            if (r.has("rating")) rv.put("rating", r.get("rating").asDouble());
            put(rv, "when", r.path("relativePublishTimeDescription").asText(null));
            String t = r.path("text").path("text").asText(null);
            if (t == null) t = r.path("originalText").path("text").asText(null);
            put(rv, "text", t);
            reviews.add(rv);
        }
        m.put("reviews", reviews);
        List<Map<String, Object>> photos = new ArrayList<>();
        for (JsonNode ph : p.path("photos")) {
            if (photos.size() >= 8) break;
            String name = ph.path("name").asText(null);
            if (name == null) continue;
            Map<String, Object> pm = new LinkedHashMap<>();
            pm.put("url", photoLink(name, 1000));
            JsonNode a = ph.path("authorAttributions");
            if (a.size() > 0) put(pm, "credit", a.get(0).path("displayName").asText(null));
            photos.add(pm);
        }
        m.put("photos", photos);
        return m;
    }

    /** The card fields shared by search results and details. */
    Map<String, Object> card(JsonNode p, Double lat, Double lng) {
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("id", p.path("id").asText());
        m.put("name", p.path("displayName").path("text").asText(""));
        put(m, "area", text(p, "shortFormattedAddress") != null ? text(p, "shortFormattedAddress") : text(p, "formattedAddress"));
        put(m, "type", p.path("primaryTypeDisplayName").path("text").asText(null));
        put(m, "typeKey", text(p, "primaryType"));
        if (p.has("rating")) m.put("rating", p.get("rating").asDouble());
        if (p.has("userRatingCount")) m.put("ratingCount", p.get("userRatingCount").asInt());
        String price = text(p, "priceLevel");
        if (price != null && price.startsWith("PRICE_LEVEL_") && !price.endsWith("UNSPECIFIED")) {
            String level = price.substring("PRICE_LEVEL_".length());
            m.put("price", level);
            m.put("priceSymbols", switch (level) {
                case "FREE" -> "Free";
                case "INEXPENSIVE" -> "Rs";
                case "MODERATE" -> "Rs Rs";
                case "EXPENSIVE" -> "Rs Rs Rs";
                default -> "Rs Rs Rs Rs";
            });
        }
        JsonNode open = p.path("currentOpeningHours").path("openNow");
        if (!open.isMissingNode() && !open.isNull()) m.put("openNow", open.asBoolean());
        double plat = p.path("location").path("latitude").asDouble(Double.NaN), plng = p.path("location").path("longitude").asDouble(Double.NaN);
        if (!Double.isNaN(plat)) {
            m.put("lat", plat);
            m.put("lng", plng);
            if (lat != null && lng != null) m.put("distanceKm", Math.round(haversineKm(lat, lng, plat, plng) * 10) / 10.0);
        }
        put(m, "mapsUrl", text(p, "googleMapsUri"));
        m.put("directionsUrl", "https://www.google.com/maps/dir/?api=1&destination="
                + URLEncoder.encode(m.get("name") + "", StandardCharsets.UTF_8)
                + (Double.isNaN(plat) ? "" : "&destination_place_id=" + URLEncoder.encode(m.get("id") + "", StandardCharsets.UTF_8)));
        JsonNode photos = p.path("photos");
        if (photos.size() > 0 && photos.get(0).hasNonNull("name")) m.put("photo", photoLink(photos.get(0).get("name").asText(), 600));
        return m;
    }

    // ---- Photos: signed links to our server, which redirects to Google's image ----

    String photoLink(String name, int width) {
        long exp = Instant.now().plus(Duration.ofHours(24)).getEpochSecond();
        return "/api/explore/photo?n=" + URLEncoder.encode(name, StandardCharsets.UTF_8) + "&w=" + width + "&e=" + exp
                + "&s=" + sign(name + "|" + width + "|" + exp);
    }

    public boolean validPhotoLink(String name, int width, long exp, String sig) {
        return name != null && sig != null && exp > Instant.now().getEpochSecond()
                && name.matches("places/[A-Za-z0-9_-]+/photos/[A-Za-z0-9_-]+")
                && java.security.MessageDigest.isEqual(sign(name + "|" + width + "|" + exp).getBytes(StandardCharsets.UTF_8),
                sig.getBytes(StandardCharsets.UTF_8));
    }

    /** Google bills every photo fetch, so the whole server makes at most this many a day (0 = no limit). */
    private final int photoDailyCap;
    private final java.util.concurrent.atomic.AtomicInteger photosToday = new java.util.concurrent.atomic.AtomicInteger();
    private volatile java.time.LocalDate photoDay = java.time.LocalDate.now();

    /** Google photo fetches so far today (for the admin page). */
    public int photosToday() { return photoDay.equals(java.time.LocalDate.now()) ? photosToday.get() : 0; }

    /** Google's direct image URL for a photo (no key in it), cached for 50 minutes. */
    public String photoUri(String name, int width) {
        requireKey();
        String cacheKey = name + "|" + width;
        var hit = photoCache.get(cacheKey);
        if (hit != null && hit.getValue().isAfter(Instant.now().minus(Duration.ofMinutes(50)))) return hit.getKey();
        java.time.LocalDate today = java.time.LocalDate.now();
        if (!today.equals(photoDay)) {
            photoDay = today;
            photosToday.set(0);
        }
        if (photoDailyCap > 0 && photosToday.incrementAndGet() > photoDailyCap) {
            // Over today's budget: the app shows the place's icon instead of a photo.
            throw new ApiException(HttpStatus.NOT_FOUND, "NO_PHOTO", "Photo not available.");
        }
        JsonNode r = get("/" + name + "/media?maxWidthPx=" + Math.max(100, Math.min(1600, width)) + "&skipHttpRedirect=true", null);
        String uri = r.path("photoUri").asText(null);
        if (uri == null) throw new ApiException(HttpStatus.NOT_FOUND, "NO_PHOTO", "Photo not available.");
        if (photoCache.size() > 5000) photoCache.clear();
        photoCache.put(cacheKey, Map.entry(uri, Instant.now()));
        return uri;
    }

    private String sign(String s) {
        try {
            Mac mac = Mac.getInstance("HmacSHA256");
            mac.init(new SecretKeySpec(signingKey, "HmacSHA256"));
            return Base64.getUrlEncoder().withoutPadding().encodeToString(mac.doFinal(s.getBytes(StandardCharsets.UTF_8))).substring(0, 22);
        } catch (Exception e) {
            throw new IllegalStateException(e);
        }
    }

    // ---- HTTP ----

    static class FieldMaskRejected extends RuntimeException {}

    private JsonNode post(String path, JsonNode body, String fields) {
        HttpRequest.Builder b = HttpRequest.newBuilder(URI.create(baseUrl + path))
                .POST(HttpRequest.BodyPublishers.ofString(body.toString())).header("Content-Type", "application/json");
        return send(b, fields);
    }

    private JsonNode get(String path, String fields) {
        return send(HttpRequest.newBuilder(URI.create(baseUrl + path)).GET(), fields);
    }

    private JsonNode send(HttpRequest.Builder b, String fields) {
        b.timeout(Duration.ofSeconds(15)).header("X-Goog-Api-Key", key);
        if (fields != null) b.header("X-Goog-FieldMask", fields);
        calls.incrementAndGet();
        try {
            HttpResponse<String> res = http.send(b.build(), HttpResponse.BodyHandlers.ofString());
            if (res.statusCode() == 400 && fields != null && res.body().contains("field")) {
                log.warn("Google Places rejected the field list: {}", res.body().length() > 400 ? res.body().substring(0, 400) : res.body());
                throw new FieldMaskRejected();
            }
            if (res.statusCode() == 404) throw new ApiException(HttpStatus.NOT_FOUND, "PLACE_NOT_FOUND", "Google Maps doesn't have that place any more.");
            if (res.statusCode() / 100 != 2) {
                log.warn("Google Places {} → {}: {}", b.build().uri().getPath(), res.statusCode(),
                        res.body().length() > 400 ? res.body().substring(0, 400) : res.body());
                throw new ApiException(HttpStatus.BAD_GATEWAY, "MAPS_UNAVAILABLE", "Google Maps isn't answering right now. Try again in a moment.");
            }
            return json.readTree(res.body());
        } catch (ApiException | FieldMaskRejected e) {
            throw e;
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            throw new ApiException(HttpStatus.BAD_GATEWAY, "MAPS_UNAVAILABLE", "Google Maps isn't answering right now. Try again in a moment.");
        } catch (Exception e) {
            log.warn("Google Places call failed: {}", e.toString());
            throw new ApiException(HttpStatus.BAD_GATEWAY, "MAPS_UNAVAILABLE", "Google Maps isn't answering right now. Try again in a moment.");
        }
    }

    private void requireKey() {
        if (!enabled()) throw new ApiException(HttpStatus.SERVICE_UNAVAILABLE, "EXPLORE_OFF", "Explore isn't switched on yet.");
    }

    static double haversineKm(double lat1, double lng1, double lat2, double lng2) {
        double r = 6371, dLat = Math.toRadians(lat2 - lat1), dLng = Math.toRadians(lng2 - lng1);
        double a = Math.sin(dLat / 2) * Math.sin(dLat / 2)
                + Math.cos(Math.toRadians(lat1)) * Math.cos(Math.toRadians(lat2)) * Math.sin(dLng / 2) * Math.sin(dLng / 2);
        return 2 * r * Math.asin(Math.sqrt(a));
    }

    private static String text(JsonNode p, String field) {
        JsonNode n = p.path(field);
        return n.isMissingNode() || n.isNull() || n.asText().isBlank() ? null : n.asText();
    }

    private static void put(Map<String, Object> m, String k, Object v) { if (v != null) m.put(k, v); }

    private static void feature(JsonNode p, List<String> out, String field, String label) {
        if (p.path(field).asBoolean(false)) out.add(label);
    }
}
