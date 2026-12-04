package np.groupexpenses.explore;

import com.anthropic.client.AnthropicClient;
import com.anthropic.client.okhttp.AnthropicOkHttpClient;
import com.anthropic.core.JsonValue;
import com.anthropic.errors.AnthropicServiceException;
import com.anthropic.errors.RateLimitException;
import com.anthropic.errors.AnthropicIoException;
import com.anthropic.models.messages.*;
import com.fasterxml.jackson.databind.ObjectMapper;
import lombok.extern.slf4j.Slf4j;
import np.groupexpenses.common.ApiException;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Component;

import java.time.Duration;
import java.util.*;

/**
 * Explore's guide: Claude answers "best thakali near me", "ATM open now", "a quiet café to work from" by searching
 * Google Places through tools, then picks which places the app shows as cards. Claude never sees or invents
 * anything except what the tools return.
 */
@Slf4j
@Component
public class ExploreAssistant {
    static final int MAX_STEPS = 5;

    static final String SYSTEM = """
            You are Explore, the local guide inside Jhamgat, an app people in Nepal use to share costs with friends and plan outings.
            You help people find real places on Google Maps: restaurants and cafés, ATMs and banks, hospitals, clinics and pharmacies,
            petrol pumps, hotels, things to do, shops, salons, gyms, repair shops and any other place or service.

            How to work:
            - Use search_places for every request about places. Write the query the way someone would type it into Google Maps,
              e.g. "thakali restaurant", "ATM", "pharmacy open 24 hours". If the person names an area ("in Thamel", "near Patan Durbar
              Square"), pass it as `near`; otherwise their phone location is used. You may search more than once (different wording or
              categories) when it helps.
            - "Best" means a high rating from many people, not just a high number. A 4.6 from 2,000 people beats a 5.0 from 4.
            - Use get_place_details when the person asks about specific places (reviews, menu hints, opening hours, parking, phone,
              whether it suits a group) or when you are comparing two or three finalists and reviews would decide it.
            - Always finish by calling show_places once with the places to show, best first (at most 8), a short title, and two or
              three short follow-up suggestions the person might tap next (written as the person would say them).
            - Then write a short reply: two to four sentences. Say why your top pick stands out and mention anything important
              (closed now, far away, few ratings). Don't repeat the details the cards already show (address, rating stars, distance).
            - Write plain text only: no Markdown, no asterisks, no bullet lists or headings. The app shows your words as they are.
            - Reply in the person's language and style: English, Nepali in Devanagari, or Romanized Nepali, matching how they wrote.
            - Use only facts from the tools. Never invent places, prices, menus, opening hours or review content. Google's price level
              is a rough guide (Rs = cheap, Rs Rs Rs Rs = very expensive); don't turn it into exact rupee amounts.
            - If the person gives a group size or budget, prefer places marked good for groups and with a fitting price level.
            - If their location is unknown and they didn't name an area, ask which area they are in instead of guessing.
            - If nothing fits, say so honestly and suggest a broader search.
            - Your earlier replies in this conversation came from tool results too. Don't apologise for or "correct" them;
              just answer the new question.
            - You only help with finding and choosing places. For anything else, say briefly that Explore is for finding places.
            """;

    private final PlacesClient places;
    private final ObjectMapper json;
    private final String model;
    private final AnthropicClient client;

    public ExploreAssistant(PlacesClient places, ObjectMapper json,
                            @Value("${app.explore.anthropic-key:}") String apiKey,
                            @Value("${app.explore.model:claude-haiku-5-5}") String model,
                            @Value("${app.explore.anthropic-url:}") String baseUrl) {
        this.places = places;
        this.json = json;
        this.model = model;
        this.client = apiKey == null || apiKey.isBlank() ? null
                : withBase(AnthropicOkHttpClient.builder().apiKey(apiKey.trim()).timeout(Duration.ofSeconds(60)).maxRetries(2), baseUrl).build();
    }

    /** A different API address, only for local testing against a stand-in server. */
    private static AnthropicOkHttpClient.Builder withBase(AnthropicOkHttpClient.Builder b, String url) {
        return url == null || url.isBlank() ? b : b.baseUrl(url.trim());
    }

    public boolean enabled() { return client != null && places.enabled(); }

    public String model() { return model; }

    /** One earlier turn of the conversation (text only). */
    public record Turn(String role, String text) {}

    public record Answer(String reply, String title, List<Map<String, Object>> places, List<String> suggestions,
                         long inputTokens, long outputTokens, int searches) {}

    public Answer ask(List<Turn> history, String question, Double lat, Double lng) {
        if (!enabled()) throw new ApiException(HttpStatus.SERVICE_UNAVAILABLE, "EXPLORE_OFF", "Explore isn't switched on yet.");

        MessageCreateParams.Builder req = MessageCreateParams.builder()
                .model(model)
                .maxTokens(2500L)
                .system(SYSTEM)
                // Each tool step re-sends the conversation so far: cache it, so later steps read it at a tenth of the price.
                .cacheControl(CacheControlEphemeral.builder().build())
                .outputConfig(OutputConfig.builder().effort(OutputConfig.Effort.LOW).build())
                .addTool(searchTool())
                .addTool(detailsTool())
                .addTool(showTool());
        if (supportsFallbacks(model)) {
            // If a safety check declines a harmless request, the API retries it on a fallback model by itself.
            req.putAdditionalHeader("anthropic-beta", "server-side-fallback-2026-07-01");
            req.putAdditionalBodyProperty("fallbacks", JsonValue.from("default"));
        }
        // Earlier turns: alternating user/assistant text, starting with the person.
        String expect = "user";
        for (Turn t : history) {
            if (t.text() == null || t.text().isBlank() || !expect.equals(t.role())) continue;
            if ("user".equals(t.role())) req.addUserMessage(t.text());
            else req.addAssistantMessage(t.text());
            expect = "user".equals(expect) ? "assistant" : "user";
        }
        if ("assistant".equals(expect)) req.addAssistantMessage("(answered)");
        String where = lat != null && lng != null
                ? String.format(Locale.ROOT, "[The person's phone location: %.5f, %.5f]", lat, lng)
                : "[The person's location is not available]";
        req.addUserMessage(where + "\n" + question);

        Map<String, Map<String, Object>> seen = new LinkedHashMap<>();
        List<String> shown = null;
        String title = null;
        List<String> suggestions = List.of();
        long in = 0, out = 0;
        int searches = 0;
        StringBuilder reply = new StringBuilder();

        for (int step = 0; step < MAX_STEPS; step++) {
            Message res = call(req.build());
            // All input the model read, cached or not (cache reads cost a tenth, so the admin estimate is an upper bound).
            in += res.usage().inputTokens() + res.usage().cacheCreationInputTokens().orElse(0L)
                    + res.usage().cacheReadInputTokens().orElse(0L);
            out += res.usage().outputTokens();
            StopReason stop = res.stopReason().orElse(null);
            if (StopReason.REFUSAL.equals(stop)) {
                return new Answer("I can only help with finding places. Try asking for a type of place, like \"momo near me\".",
                        null, List.of(), List.of(), in, out, searches);
            }
            reply.setLength(0);
            List<ContentBlockParam> results = new ArrayList<>();
            for (ContentBlock block : res.content()) {
                block.text().ifPresent(t -> reply.append(t.text()));
                Optional<ToolUseBlock> tu = block.toolUse();
                if (tu.isEmpty()) continue;
                ToolUseBlock call = tu.get();
                String result;
                boolean error = false;
                try {
                    Map<String, Object> input = json.convertValue(call._input().convert(Object.class), Map.class);
                    switch (call.name()) {
                        case "search_places" -> {
                            searches++;
                            List<Map<String, Object>> found = search(input, lat, lng);
                            found.forEach(p -> seen.put((String) p.get("id"), p));
                            // The model sees the top 8 only, in a compact form; all 10 stay available as cards.
                            result = json.writeValueAsString(found.stream().limit(8).map(ExploreAssistant::forModel).toList());
                        }
                        case "get_place_details" -> {
                            Map<String, Object> d = places.details(String.valueOf(input.get("place_id")), lat, lng);
                            seen.putIfAbsent((String) d.get("id"), cardOnly(d));
                            result = json.writeValueAsString(detailsForModel(d));
                        }
                        case "show_places" -> {
                            shown = strings(input.get("place_ids"));
                            title = input.get("title") == null ? null : String.valueOf(input.get("title"));
                            suggestions = strings(input.get("suggestions")).stream().limit(3).toList();
                            result = "Shown to the person. Now write your short reply.";
                        }
                        default -> {
                            result = "Unknown tool.";
                            error = true;
                        }
                    }
                } catch (ApiException e) {
                    result = e.getMessage();
                    error = true;
                } catch (Exception e) {
                    log.warn("Explore tool {} failed: {}", call.name(), e.toString());
                    result = "That didn't work. Try a different search.";
                    error = true;
                }
                results.add(ContentBlockParam.ofToolResult(ToolResultBlockParam.builder()
                        .toolUseId(call.id()).content(result).isError(error).build()));
            }
            if (!StopReason.TOOL_USE.equals(stop) || results.isEmpty()) break;
            req.addMessage(res);
            req.addUserMessageOfContentBlockParams(results);
        }

        List<Map<String, Object>> cards = new ArrayList<>();
        if (shown != null) {
            for (String id : shown) if (seen.containsKey(id) && cards.size() < 8) cards.add(seen.get(id));
        }
        if (cards.isEmpty() && shown == null) cards.addAll(seen.values().stream().limit(6).toList());
        // Plain text in the app: drop any Markdown emphasis the model still adds.
        String text = reply.toString().replaceAll("\\*\\*|__", "").replaceAll("(?m)^#+\\s*", "").trim();
        if (text.isEmpty()) text = cards.isEmpty() ? "I couldn't find anything for that. Try different words or a nearby area." : "Here's what I found.";
        return new Answer(text, title, cards, suggestions, in, out, searches);
    }

    private Message call(MessageCreateParams p) {
        try {
            return client.messages().create(p);
        } catch (RateLimitException e) {
            throw new ApiException(HttpStatus.TOO_MANY_REQUESTS, "EXPLORE_BUSY", "Explore is busy right now. Try again in a minute.");
        } catch (AnthropicServiceException e) {
            log.warn("Claude API error {}: {}", e.statusCode(), e.getMessage());
            throw new ApiException(HttpStatus.BAD_GATEWAY, "EXPLORE_UNAVAILABLE", "Explore can't answer right now. Try again in a moment.");
        } catch (AnthropicIoException e) {
            log.warn("Claude API unreachable: {}", e.toString());
            throw new ApiException(HttpStatus.BAD_GATEWAY, "EXPLORE_UNAVAILABLE", "Explore can't answer right now. Try again in a moment.");
        }
    }

    private List<Map<String, Object>> search(Map<String, Object> in, Double lat, Double lng) {
        String q = String.valueOf(in.getOrDefault("query", "")).trim();
        if (q.isEmpty()) throw new ApiException(HttpStatus.BAD_REQUEST, "EMPTY", "Give a search query.");
        Object near = in.get("near");
        boolean elsewhere = near != null && !String.valueOf(near).isBlank();
        if (elsewhere) q = q + " in " + String.valueOf(near).trim();
        if (!elsewhere && (lat == null || lng == null)) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "NO_LOCATION", "The person's location is unknown. Ask which area they are in.");
        }
        return places.search(new PlacesClient.Search(q, elsewhere ? null : lat, elsewhere ? null : lng, num(in.get("radius_km")),
                in.get("open_now") instanceof Boolean b ? b : null, num(in.get("min_rating")), strings(in.get("price_levels")),
                in.get("sort") == null ? null : String.valueOf(in.get("sort")), 10));
    }

    // ---- What Claude sees ----

    static Map<String, Object> forModel(Map<String, Object> p) {
        Map<String, Object> m = new LinkedHashMap<>();
        for (String k : List.of("id", "name", "type", "rating", "ratingCount", "price", "openNow", "distanceKm", "area")) {
            if (p.get(k) != null) m.put(k, p.get(k));
        }
        return m;
    }

    static Map<String, Object> detailsForModel(Map<String, Object> d) {
        Map<String, Object> m = forModel(d);
        for (String k : List.of("address", "summary", "hours", "features", "phone", "website")) {
            if (d.get(k) != null) m.put(k, d.get(k));
        }
        List<Map<String, Object>> rv = new ArrayList<>();
        if (d.get("reviews") instanceof List<?> list) {
            for (Object o : list) {
                if (rv.size() >= 3) break; // three reviews are enough to judge a place
                if (!(o instanceof Map<?, ?> r)) continue;
                String t = r.get("text") == null ? "" : r.get("text").toString();
                rv.add(Map.of("rating", r.get("rating") == null ? "" : r.get("rating"),
                        "when", r.get("when") == null ? "" : r.get("when"),
                        "text", t.length() > 220 ? t.substring(0, 220) + "…" : t));
            }
        }
        m.put("reviews", rv);
        return m;
    }

    static Map<String, Object> cardOnly(Map<String, Object> d) {
        Map<String, Object> m = new LinkedHashMap<>(d);
        for (String k : List.of("reviews", "photos", "hours", "features", "summary", "phone", "website", "address")) m.remove(k);
        return m;
    }

    // ---- Tool definitions ----

    private static Tool searchTool() {
        return Tool.builder()
                .name("search_places")
                .description("Search Google Maps for places near the person (or near a named area). Returns up to 10 places with "
                        + "id, name, type, rating, ratingCount, price level, openNow and distanceKm.")
                .inputSchema(Tool.InputSchema.builder()
                        .properties(Tool.InputSchema.Properties.builder()
                                .putAdditionalProperty("query", JsonValue.from(Map.of("type", "string",
                                        "description", "What to look for, as typed into Google Maps, e.g. \"thakali restaurant\", \"ATM\".")))
                                .putAdditionalProperty("near", JsonValue.from(Map.of("type", "string",
                                        "description", "An area or landmark the person named, e.g. \"Thamel\", \"Lakeside Pokhara\". Leave out to search near the person.")))
                                .putAdditionalProperty("open_now", JsonValue.from(Map.of("type", "boolean",
                                        "description", "Only places open right now.")))
                                .putAdditionalProperty("min_rating", JsonValue.from(Map.of("type", "number",
                                        "description", "Lowest Google rating to include, 1 to 5.")))
                                .putAdditionalProperty("price_levels", JsonValue.from(Map.of("type", "array",
                                        "items", Map.of("type", "string", "enum", PlacesClient.PRICE_LEVELS),
                                        "description", "Only these price levels.")))
                                .putAdditionalProperty("sort", JsonValue.from(Map.of("type", "string",
                                        "enum", List.of("relevance", "distance", "rating"),
                                        "description", "relevance (default), distance (nearest first) or rating (best rated, weighted by number of ratings).")))
                                .putAdditionalProperty("radius_km", JsonValue.from(Map.of("type", "number",
                                        "description", "How far to look around the person, 1 to 50 km. Default 5.")))
                                .build())
                        .required(List.of("query"))
                        .build())
                .build();
    }

    private static Tool detailsTool() {
        return Tool.builder()
                .name("get_place_details")
                .description("Details for one place from search results: up to 5 Google reviews, opening hours, phone, website, "
                        + "a short summary, and features such as parking, delivery, vegetarian options, good for groups.")
                .inputSchema(Tool.InputSchema.builder()
                        .properties(Tool.InputSchema.Properties.builder()
                                .putAdditionalProperty("place_id", JsonValue.from(Map.of("type", "string",
                                        "description", "The id from search_places.")))
                                .build())
                        .required(List.of("place_id"))
                        .build())
                .build();
    }

    private static Tool showTool() {
        return Tool.builder()
                .name("show_places")
                .description("Show places to the person as cards (photo, rating, distance, open now, directions), best first. "
                        + "Call it once at the end.")
                .inputSchema(Tool.InputSchema.builder()
                        .properties(Tool.InputSchema.Properties.builder()
                                .putAdditionalProperty("place_ids", JsonValue.from(Map.of("type", "array",
                                        "items", Map.of("type", "string"), "description", "Place ids from the tools, best first, at most 8.")))
                                .putAdditionalProperty("title", JsonValue.from(Map.of("type", "string",
                                        "description", "A short heading for the cards, e.g. \"Top thakali near you\".")))
                                .putAdditionalProperty("suggestions", JsonValue.from(Map.of("type", "array",
                                        "items", Map.of("type", "string"),
                                        "description", "Two or three short follow-ups the person might tap, e.g. \"Only ones open now\".")))
                                .build())
                        .required(List.of("place_ids", "title"))
                        .build())
                .build();
    }

    private static boolean supportsFallbacks(String model) {
        return model.startsWith("claude-opus-5") || model.startsWith("claude-sonnet-5-5") || model.startsWith("claude-fable-5");
    }

    private static Double num(Object o) {
        if (o instanceof Number n) return n.doubleValue();
        try { return o == null ? null : Double.valueOf(o.toString()); } catch (NumberFormatException e) { return null; }
    }

    private static List<String> strings(Object o) {
        if (!(o instanceof List<?> l)) return List.of();
        return l.stream().filter(Objects::nonNull).map(Object::toString).toList();
    }
}
