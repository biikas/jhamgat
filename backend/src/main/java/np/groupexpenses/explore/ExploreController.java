package np.groupexpenses.explore;

import jakarta.servlet.http.HttpServletResponse;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.common.Auth;
import np.groupexpenses.explore.ExploreEntities.*;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;

import java.io.IOException;
import java.time.*;
import java.util.*;
import java.util.concurrent.ConcurrentHashMap;

/**
 * Explore: find any place on Google Maps by asking in plain words (Claude) or by tapping a category (direct search).
 * Place details, photos, saved places and recent questions.
 */
@Slf4j
@RestController
@RequestMapping("/api/explore")
@RequiredArgsConstructor
public class ExploreController {
    static final ZoneId NEPAL = ZoneId.of("Asia/Kathmandu");

    private final ExploreAssistant assistant;
    private final PlacesClient places;
    private final WikiPhotos wiki;
    private final Weather weather;
    private final SavedPlaceRepository saved;
    private final ExploreQueryRepository queries;
    private final np.groupexpenses.premium.PremiumService premium;

    @Value("${app.explore.daily-questions:40}")
    private int dailyQuestions;
    @Value("${app.explore.daily-browses:300}")
    private int dailyBrowses;

    /** Extra questions earned today by watching a short ad (opt-in, at most [MAX_AD_BONUS] a day). */
    private final Map<Long, int[]> adBonus = new ConcurrentHashMap<>();
    private volatile LocalDate adBonusDay = LocalDate.now(NEPAL);
    static final int MAX_AD_BONUS = 3;

    /** Category taps and filter changes per person per day (no AI, Google only). */
    private final Map<Long, int[]> browses = new ConcurrentHashMap<>();
    private volatile LocalDate browseDay = LocalDate.now(NEPAL);

    @GetMapping("/status")
    public Map<String, Object> status(@Auth Long me) {
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("enabled", places.enabled());
        m.put("ai", assistant.enabled());
        int limit = premium.exploreQuestions(me, dailyQuestions) + bonusOf(me);
        m.put("dailyQuestions", limit);
        m.put("questionsLeft", Math.max(0, limit - queries.countByUserIdAndCreatedAtAfter(me, startOfToday())));
        m.put("adRewardsLeft", premium.adsOn() ? MAX_AD_BONUS - bonusOf(me) : 0);
        return m;
    }

    /** After a rewarded ad the person chose to watch: one more question today (at most [MAX_AD_BONUS] a day). */
    @PostMapping("/ad-reward")
    public Map<String, Object> adReward(@Auth Long me) {
        if (!premium.adsOn()) throw new ApiException(HttpStatus.BAD_REQUEST, "ADS_OFF", "Extra questions aren't available right now.");
        rollAdDay();
        int[] n = adBonus.computeIfAbsent(me, k -> new int[1]);
        synchronized (n) {
            if (n[0] >= MAX_AD_BONUS) throw new ApiException(HttpStatus.TOO_MANY_REQUESTS, "AD_REWARD_LIMIT", "That's all the extra questions for today. More tomorrow!");
            n[0]++;
        }
        return status(me);
    }

    private int bonusOf(Long me) {
        rollAdDay();
        int[] n = adBonus.get(me);
        return n == null ? 0 : n[0];
    }

    private void rollAdDay() {
        LocalDate today = LocalDate.now(NEPAL);
        if (!today.equals(adBonusDay)) {
            adBonus.clear();
            adBonusDay = today;
        }
    }

    /** Direct search for category chips and filters: fast, no AI. */
    @GetMapping("/nearby")
    public Map<String, Object> nearby(@Auth Long me, @RequestParam String q, @RequestParam(required = false) Double lat,
                                      @RequestParam(required = false) Double lng, @RequestParam(required = false) Boolean openNow,
                                      @RequestParam(required = false) Double minRating, @RequestParam(required = false) List<String> price,
                                      @RequestParam(required = false) String sort, @RequestParam(required = false) Double radiusKm) {
        String query = q == null ? "" : q.trim();
        if (query.isEmpty() || query.length() > 200) throw new ApiException(HttpStatus.BAD_REQUEST, "BAD_QUERY", "Type what you're looking for.");
        countBrowse(me);
        boolean located = lat != null && lng != null && validCoords(lat, lng);
        if (!located && !query.toLowerCase(Locale.ROOT).contains(" in ")) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "NO_LOCATION", "Turn on location, or add an area, like \"ATM in Baneshwor\".");
        }
        List<Map<String, Object>> found = places.search(new PlacesClient.Search(query, located ? lat : null, located ? lng : null,
                radiusKm, openNow, minRating, price, sort, 20));
        return Map.of("places", found);
    }

    /**
     * Free photos for the where-to-go ideas and plan cards (Wikipedia / Wikimedia Commons, not Google, so no charge):
     * up to 12 place names or topics separated by "|" → {url, credit} each (missing ones left out).
     */
    /** The weather now at (about) this place, for the Explore header; {"weather": null} when it can't be had. */
    @GetMapping("/weather")
    public Map<String, Object> weather(@Auth Long me, @RequestParam double lat, @RequestParam double lng) {
        Map<String, Object> out = new java.util.HashMap<>();
        out.put("weather", weather.now(lat, lng));
        return out;
    }

    @GetMapping("/spot-photos")
    public Map<String, Object> spotPhotos(@Auth Long me, @RequestParam String q) {
        Map<String, Object> out = new java.util.LinkedHashMap<>();
        for (String one : java.util.Arrays.stream(q.split("\\|")).map(String::trim).filter(x -> !x.isBlank() && x.length() <= 120).distinct().limit(12).toList()) {
            Map<String, String> p = wiki.photo(one, 800);
            if (p != null) out.put(one, p);
        }
        return Map.of("photos", out);
    }

    public record AskRequest(String question, Double lat, Double lng, List<ExploreAssistant.Turn> history) {}

    /** Ask in plain words: "best thakali near me", "ATM open now", "quiet café to work from". */
    @PostMapping("/ask")
    public Map<String, Object> ask(@Auth Long me, @RequestBody AskRequest body) {
        String question = body.question() == null ? "" : body.question().strip();
        if (question.isEmpty()) throw new ApiException(HttpStatus.BAD_REQUEST, "BAD_QUERY", "Type what you're looking for.");
        if (question.length() > 500) throw new ApiException(HttpStatus.BAD_REQUEST, "TOO_LONG", "Keep it under 500 characters.");
        if (!assistant.enabled()) throw new ApiException(HttpStatus.SERVICE_UNAVAILABLE, "EXPLORE_OFF", "Explore isn't switched on yet.");
        long used = queries.countByUserIdAndCreatedAtAfter(me, startOfToday());
        int limit = premium.exploreQuestions(me, dailyQuestions) + bonusOf(me);
        if (used >= limit) {
            throw new ApiException(HttpStatus.TOO_MANY_REQUESTS, "EXPLORE_LIMIT",
                    "You've asked " + limit + " questions today. Use the categories and filters, or ask again tomorrow.");
        }
        boolean located = body.lat() != null && body.lng() != null && validCoords(body.lat(), body.lng());
        List<ExploreAssistant.Turn> history = body.history() == null ? List.of()
                : body.history().stream().filter(t -> t != null && t.text() != null)
                // Only the last few turns, shortened: enough for follow-ups ("only ones open now"), far fewer tokens.
                .map(t -> new ExploreAssistant.Turn(t.role(), t.text().length() > 600 ? t.text().substring(0, 600) : t.text()))
                .toList();
        if (history.size() > 4) history = history.subList(history.size() - 4, history.size());

        ExploreQuery log = new ExploreQuery();
        log.setUserId(me);
        log.setQuestion(question.length() > 1000 ? question.substring(0, 1000) : question);
        long start = System.currentTimeMillis();
        try {
            ExploreAssistant.Answer a = assistant.ask(history, question, located ? body.lat() : null, located ? body.lng() : null);
            log.setStatus("OK");
            log.setReply(a.reply());
            log.setPlaceIds(String.join(",", a.places().stream().map(p -> String.valueOf(p.get("id"))).toList()));
            log.setInputTokens(a.inputTokens());
            log.setOutputTokens(a.outputTokens());
            log.setSearches(a.searches());
            Map<String, Object> m = new LinkedHashMap<>();
            m.put("reply", a.reply());
            m.put("title", a.title());
            m.put("places", markSaved(me, a.places()));
            m.put("suggestions", a.suggestions());
            m.put("questionsLeft", Math.max(0, limit - used - 1));
            return m;
        } catch (RuntimeException e) {
            log.setStatus("FAILED");
            log.setReply(e.getMessage());
            throw e;
        } finally {
            log.setMillis(System.currentTimeMillis() - start);
            queries.save(log);
        }
    }

    @GetMapping("/places/{placeId}")
    public Map<String, Object> place(@Auth Long me, @PathVariable String placeId, @RequestParam(required = false) Double lat,
                                     @RequestParam(required = false) Double lng) {
        countBrowse(me);
        boolean located = lat != null && lng != null && validCoords(lat, lng);
        Map<String, Object> d = new LinkedHashMap<>(places.details(placeId, located ? lat : null, located ? lng : null));
        d.put("saved", saved.existsByUserIdAndPlaceId(me, placeId));
        return d;
    }

    /** Signed photo link → Google's image. Public, because image widgets can't send the sign-in header. */
    @GetMapping("/photo")
    public void photo(@RequestParam String n, @RequestParam(defaultValue = "600") int w, @RequestParam long e, @RequestParam String s,
                      HttpServletResponse res) throws IOException {
        if (!places.validPhotoLink(n, w, e, s)) {
            res.sendError(404);
            return;
        }
        try {
            res.setHeader("Cache-Control", "private, max-age=3000");
            res.sendRedirect(places.photoUri(n, w));
        } catch (ApiException ex) {
            res.sendError(404);
        }
    }

    // ---- Saved places ----

    @GetMapping("/saved")
    public List<Map<String, Object>> savedList(@Auth Long me) {
        return saved.findByUserIdOrderByIdDesc(me).stream().map(s -> {
            Map<String, Object> m = new LinkedHashMap<>();
            m.put("id", s.getPlaceId());
            m.put("name", s.getLabel());
            if (s.getKind() != null) m.put("type", s.getKind());
            m.put("savedAt", s.getCreatedAt());
            return m;
        }).toList();
    }

    public record SaveRequest(String placeId, String name, String type) {}

    @PostMapping("/saved")
    @Transactional
    public Map<String, Object> save(@Auth Long me, @RequestBody SaveRequest body) {
        if (body.placeId() == null || !body.placeId().matches("[A-Za-z0-9_-]{10,300}") || body.name() == null || body.name().isBlank()) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "BAD_PLACE", "That place can't be saved.");
        }
        if (saved.findByUserIdAndPlaceId(me, body.placeId()).isEmpty()) {
            if (saved.findByUserIdOrderByIdDesc(me).size() >= 500) {
                throw new ApiException(HttpStatus.BAD_REQUEST, "TOO_MANY", "You've saved 500 places. Remove some first.");
            }
            SavedPlace s = new SavedPlace();
            s.setUserId(me);
            s.setPlaceId(body.placeId());
            s.setLabel(body.name().strip().length() > 200 ? body.name().strip().substring(0, 200) : body.name().strip());
            if (body.type() != null && !body.type().isBlank()) s.setKind(body.type().length() > 100 ? body.type().substring(0, 100) : body.type());
            saved.save(s);
        }
        return Map.of("saved", true);
    }

    @DeleteMapping("/saved/{placeId}")
    @Transactional
    public Map<String, Object> unsave(@Auth Long me, @PathVariable String placeId) {
        saved.findByUserIdAndPlaceId(me, placeId).ifPresent(saved::delete);
        return Map.of("saved", false);
    }

    /** The person's recent questions, newest first, without repeats. */
    @GetMapping("/recent")
    public List<String> recent(@Auth Long me) {
        LinkedHashSet<String> out = new LinkedHashSet<>();
        for (ExploreQuery q : queries.findTop30ByUserIdOrderByIdDesc(me)) {
            if ("OK".equals(q.getStatus())) out.add(q.getQuestion());
            if (out.size() >= 8) break;
        }
        return new ArrayList<>(out);
    }

    @DeleteMapping("/recent")
    @Transactional
    public Map<String, Object> clearRecent(@Auth Long me) {
        // Keep the rows for the daily limit; just hide the questions.
        for (ExploreQuery q : queries.findTop30ByUserIdOrderByIdDesc(me)) {
            if ("OK".equals(q.getStatus())) q.setStatus("CLEARED");
        }
        return Map.of("cleared", true);
    }

    // ---- helpers ----

    private List<Map<String, Object>> markSaved(Long me, List<Map<String, Object>> list) {
        Set<String> mine = new HashSet<>();
        saved.findByUserIdOrderByIdDesc(me).forEach(s -> mine.add(s.getPlaceId()));
        return list.stream().map(p -> {
            Map<String, Object> m = new LinkedHashMap<>(p);
            m.put("saved", mine.contains(String.valueOf(p.get("id"))));
            return m;
        }).toList();
    }

    private void countBrowse(Long me) {
        LocalDate today = LocalDate.now(NEPAL);
        if (!today.equals(browseDay)) {
            browses.clear();
            browseDay = today;
        }
        int[] n = browses.computeIfAbsent(me, k -> new int[1]);
        synchronized (n) {
            if (n[0] >= dailyBrowses) {
                throw new ApiException(HttpStatus.TOO_MANY_REQUESTS, "EXPLORE_LIMIT", "That's a lot of searching for one day. Try again tomorrow.");
            }
            n[0]++;
        }
    }

    static Instant startOfToday() { return LocalDate.now(NEPAL).atStartOfDay(NEPAL).toInstant(); }

    static boolean validCoords(double lat, double lng) { return lat >= -90 && lat <= 90 && lng >= -180 && lng <= 180 && !(lat == 0 && lng == 0); }
}
