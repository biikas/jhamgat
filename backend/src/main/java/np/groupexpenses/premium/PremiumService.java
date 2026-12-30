package np.groupexpenses.premium;

import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.common.AppSettings;
import np.groupexpenses.user.User;
import np.groupexpenses.user.UserRepository;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.*;
import java.time.format.DateTimeFormatter;
import java.util.*;

/**
 * Jhamgat Premium: who has it, what it gives, and the switch that shows or hides it in the apps.
 *
 * <p>Admin → Premium sets the mode: OFF (no app shows anything about buying Premium), TEST (only the listed test phones
 * see it) or ON (everyone). People who already paid keep their benefits while selling is off.
 */
@Slf4j
@Service
@RequiredArgsConstructor
public class PremiumService {
    public static final ZoneId NEPAL = ZoneId.of("Asia/Kathmandu");

    public static final String MODE = "premium.mode", TEST_PHONES = "premium.testPhones", WHATSAPP = "premium.whatsapp",
            PRICE_30 = "premium.price30", PRICE_90 = "premium.price90", PRICE_365 = "premium.price365",
            EXPLORE_QUESTIONS = "premium.exploreQuestions", ASSISTANT_MESSAGES = "premium.assistantMessages",
            EFFECTS_PER_DAY = "premium.effectsPerDay", NUDGES_PER_DAY = "premium.nudgesPerDay", ADS = "ads.enabled",
            FLOW = "premium.flow", FREE_MAX_DAYS = "premium.freeMaxDays";

    /** How people get Premium after picking a plan: PAID (WhatsApp, the team approves) or FREE (a limited-time gift). */
    public String flow() { return "FREE".equalsIgnoreCase(settings.get(FLOW)) ? "FREE" : "PAID"; }

    /** In the free flow, each person gets the gift once; after that it's the paid flow for them. */
    public boolean freeFor(Long userId) { return "FREE".equals(flow()) && !requests.existsByUserIdAndStatus(userId, "FREE"); }

    /** The animated avatar effects ("5 Premium avatars"). */
    public static final List<String> AURAS = List.of("fire", "thunder", "frost", "cosmic", "lava", "aurora", "smoke", "sakura", "gold");
    /** Chat effects that play over the whole chat, with the plain text older apps show. */
    public static final Map<String, String> EFFECTS = new LinkedHashMap<>();
    /** Nudge templates: one tap sends a friend a styled nudge. */
    public static final Map<String, String> NUDGES = new LinkedHashMap<>();

    static {
        EFFECTS.put("thunder", "⚡ brought thunder to the chat");
        EFFECTS.put("rain", "🌧️ made it rain in the chat");
        EFFECTS.put("lava", "🌋 flooded the chat with lava");
        EFFECTS.put("fire", "🔥 set the chat on fire");
        EFFECTS.put("snow", "❄️ made it snow in the chat");
        EFFECTS.put("fireworks", "🎆 lit fireworks in the chat");

        NUDGES.put("momo", "Momo tonight? 🥟");
        NUDGES.put("chiya", "Chiya break? ☕");
        NUDGES.put("plan", "Let's plan something this weekend 🏔️");
        NUDGES.put("game", "Ludo or Callbreak? I'm ready 🎲");
        NUDGES.put("settle", "Friendly nudge: let's settle up when you can 💸");
        NUDGES.put("call", "Call me when you're free 📞");
        NUDGES.put("miss", "Miss you! Let's meet soon 🤗");
        NUDGES.put("bday", "Happy birthday! Have the best day 🎂");
    }

    public record Plan(String code, int days, String label, String priceKey, int defaultPrice) {}
    public static final List<Plan> PLANS = List.of(
            new Plan("M1", 30, "30 days", PRICE_30, 199),
            new Plan("M3", 90, "90 days", PRICE_90, 549),
            new Plan("Y1", 365, "1 year", PRICE_365, 1600));

    private final AppSettings settings;
    private final UserRepository users;
    private final PremiumEntities.SubscriptionRepo subs;
    private final PremiumEntities.RequestRepo requests;
    private final PremiumEntities.DailyRepo daily;
    private final org.springframework.beans.factory.ObjectProvider<np.groupexpenses.official.OfficialThreads> officialThreads;

    // ------------------------------------------------------------------ the switch

    public String mode() {
        String m = settings.get(MODE);
        return m == null ? "OFF" : m.trim().toUpperCase();
    }

    /** Premium is retired (Dec 2026): everything it gave is free for everyone, so no app offers it any more. */
    public boolean visibleTo(User u) { return false; }

    public int setting(String key, int fallback) {
        int v = settings.getInt(key);
        return v > 0 ? v : fallback;
    }

    public int price(Plan p) { return setting(p.priceKey(), p.defaultPrice()); }

    public Plan plan(String code) {
        return PLANS.stream().filter(p -> p.code().equalsIgnoreCase(code == null ? "" : code.trim())).findFirst()
                .orElseThrow(() -> ApiException.bad("PLAN", "Pick a Premium plan."));
    }

    // ------------------------------------------------------------------ limits that Premium raises

    public boolean isPremium(Long userId) {
        return userId != null && users.findById(userId).map(User::isPremium).orElse(false);
    }

    /** Explore answers a day: the same for everyone. */
    public int exploreQuestions(Long userId, int free) { return free; }

    /** Ads (AdMob) on or off for every app at once, from Admin → Extras. On unless switched off. */
    public boolean adsOn() { return !"false".equals(settings.get(ADS)); }

    /** Jhamgat assistant messages a day: the same for everyone. */
    public int assistantMessages(Long userId, int free) { return free; }

    /** Game points: no boosts, everyone earns the same. */
    public int boostPoints(Long userId, int pts) { return pts; }

    static LocalDate today() { return LocalDate.now(NEPAL); }

    PremiumEntities.Daily todayOf(Long userId) {
        return daily.findById(new PremiumEntities.DailyKey(userId, today())).orElseGet(() -> {
            PremiumEntities.Daily d = new PremiumEntities.Daily();
            d.setUserId(userId);
            d.setDay(today());
            return d;
        });
    }

    public int effectsLeft(Long userId) { return Math.max(0, setting(EFFECTS_PER_DAY, 5) - todayOf(userId).getEffects()); }

    public int nudgesLeft(Long userId) { return Math.max(0, setting(NUDGES_PER_DAY, 5) - todayOf(userId).getNudges()); }

    /** Uses one chat effect, or says why not. */
    @Transactional
    public void useEffect(Long userId, String effect) {
        if (!EFFECTS.containsKey(effect)) throw ApiException.bad("EFFECT", "That effect isn't available.");
        PremiumEntities.Daily d = todayOf(userId);
        if (d.getEffects() >= setting(EFFECTS_PER_DAY, 5)) {
            throw new ApiException(HttpStatus.TOO_MANY_REQUESTS, "EFFECT_LIMIT", "You've used today's " + setting(EFFECTS_PER_DAY, 5) + " effects. More tomorrow!");
        }
        d.setEffects(d.getEffects() + 1);
        daily.save(d);
    }

    @Transactional
    public void useNudge(Long userId) {
        PremiumEntities.Daily d = todayOf(userId);
        if (d.getNudges() >= setting(NUDGES_PER_DAY, 5)) {
            throw new ApiException(HttpStatus.TOO_MANY_REQUESTS, "NUDGE_LIMIT", "You've sent today's " + setting(NUDGES_PER_DAY, 5) + " nudges. More tomorrow!");
        }
        d.setNudges(d.getNudges() + 1);
        daily.save(d);
    }

    /** Counts one message to the Premium guide; at most 30 a day so nobody runs up the Claude bill. */
    @Transactional
    public void useGuide(Long userId) {
        PremiumEntities.Daily d = todayOf(userId);
        if (d.getSales() >= 30) throw new ApiException(HttpStatus.TOO_MANY_REQUESTS, "GUIDE_LIMIT", "That's enough questions for today. Let's continue tomorrow!");
        d.setSales(d.getSales() + 1);
        daily.save(d);
    }

    // ------------------------------------------------------------------ buying and granting

    public String whatsapp() {
        String w = settings.get(WHATSAPP);
        return w == null ? null : w.replaceAll("[^0-9]", "");
    }

    /** The person picked a plan: one open request per person (a new pick replaces the plan of the open one). */
    @Transactional
    public PremiumEntities.Request request(User u, String planCode) {
        if (!visibleTo(u)) throw ApiException.forbidden("Premium isn't available right now.");
        Plan p = plan(planCode);
        PremiumEntities.Request r = requests.findFirstByUserIdAndStatusOrderByIdDesc(u.getId(), "PENDING").orElseGet(PremiumEntities.Request::new);
        r.setUserId(u.getId());
        r.setPlan(p.code());
        r.setPrice(price(p));
        r.setStatus("PENDING");
        r.setCreatedAt(Instant.now());
        return requests.save(r);
    }

    /**
     * The free flow: the person picked a plan, and gets it as a gift straight away (capped by premium.freeMaxDays when set).
     * Recorded as a FREE request so it's given once per person and shows in the admin history.
     */
    @Transactional
    public User giftFree(User u, String planCode) {
        if (!visibleTo(u)) throw ApiException.forbidden("Premium isn't available right now.");
        if (!freeFor(u.getId())) throw ApiException.conflict("FREE_USED", "You've already had Premium as a gift.");
        Plan p = plan(planCode);
        int cap = setting(FREE_MAX_DAYS, 0);
        int days = cap > 0 ? Math.min(cap, p.days()) : p.days();
        PremiumEntities.Request r = requests.findFirstByUserIdAndStatusOrderByIdDesc(u.getId(), "PENDING").orElseGet(PremiumEntities.Request::new);
        r.setUserId(u.getId());
        r.setPlan(p.code());
        r.setPrice(0);
        r.setStatus("FREE");
        r.setCreatedAt(r.getCreatedAt() == null ? Instant.now() : r.getCreatedAt());
        r.setDecidedAt(Instant.now());
        r.setNote(days + " days free");
        requests.save(r);
        return grant(u.getId(), p.code(), days, 0, null, "Free gift (request #" + r.getId() + ")");
    }

    /** Adds the plan's days to this person's Premium (from today, or from when the current one ends) and tells them. */
    @Transactional
    public User grant(Long userId, String planCode, Integer days, Integer price, Long adminId, String note) {
        User u = users.findById(userId).orElseThrow(() -> ApiException.notFound("User"));
        Plan p = planCode == null ? null : plan(planCode);
        int d = days != null && days > 0 ? days : p != null ? p.days() : 30;
        Instant from = u.isPremium() ? u.getPremiumUntil() : Instant.now();
        Instant until = from.plus(Duration.ofDays(d));
        u.setPremiumUntil(until);
        if (u.getAvatarAura() == null) u.setAvatarAura("fire");
        users.save(u);
        PremiumEntities.Subscription s = new PremiumEntities.Subscription();
        s.setUserId(userId);
        s.setPlan(p == null ? "CUSTOM" : p.code());
        s.setDays(d);
        s.setPrice(price != null ? price : p == null ? null : price(p));
        s.setStartsAt(from);
        s.setEndsAt(until);
        s.setStatus("ACTIVE");
        s.setGrantedBy(adminId);
        s.setNote(note);
        subs.save(s);
        String date = DateTimeFormatter.ofPattern("d MMM yyyy").format(until.atZone(NEPAL));
        boolean gift = price != null && price == 0 && adminId == null;
        tell(userId, gift
                ? "🎁 Jhamgat Premium is yours, free, until " + date + ". Thank you for being part of Jhamgat: you're valuable to us. "
                        + "Open Profile → Jhamgat Premium to pick your animated avatar and try chat effects."
                : "🎉 Jhamgat Premium is on! Thank you for supporting Jhamgat. It's active until " + date
                        + ". Open Profile → Jhamgat Premium to pick your animated avatar and try chat effects.");
        return u;
    }

    @Transactional
    public void revoke(Long userId, Long adminId, String note) {
        User u = users.findById(userId).orElseThrow(() -> ApiException.notFound("User"));
        if (!u.isPremium()) return;
        PremiumEntities.Subscription s = new PremiumEntities.Subscription();
        s.setUserId(userId);
        s.setPlan("REVOKE");
        s.setDays(0);
        s.setStartsAt(Instant.now());
        s.setEndsAt(Instant.now());
        s.setStatus("REVOKED");
        s.setGrantedBy(adminId);
        s.setNote(note);
        subs.save(s);
        u.setPremiumUntil(Instant.now());
        users.save(u);
    }

    @Transactional
    public void approve(Long requestId, Long adminId) {
        PremiumEntities.Request r = requests.findById(requestId).orElseThrow(() -> ApiException.notFound("Request"));
        if (!"PENDING".equals(r.getStatus())) return;
        r.setStatus("APPROVED");
        r.setDecidedAt(Instant.now());
        r.setDecidedBy(adminId);
        requests.save(r);
        grant(r.getUserId(), r.getPlan(), null, r.getPrice(), adminId, "Request #" + r.getId());
    }

    @Transactional
    public void reject(Long requestId, Long adminId, String note) {
        PremiumEntities.Request r = requests.findById(requestId).orElseThrow(() -> ApiException.notFound("Request"));
        if (!"PENDING".equals(r.getStatus())) return;
        r.setStatus("REJECTED");
        r.setDecidedAt(Instant.now());
        r.setDecidedBy(adminId);
        r.setNote(note);
        requests.save(r);
        if (note != null && !note.isBlank()) tell(r.getUserId(), "About your Jhamgat Premium request: " + note.trim());
    }

    /** A message from Jhamgat in the person's official chat, with a notification. */
    void tell(Long userId, String text) {
        try {
            var official = officialThreads.getObject();
            official.post(official.ensure(userId).getId(), text, null, np.groupexpenses.chat.Message.Kind.TEXT, true);
        } catch (Exception e) {
            log.warn("Premium: couldn't message user {}: {}", userId, e.toString());
        }
    }

    // ------------------------------------------------------------------ what the app is told

    public Map<String, Object> status(User u) {
        Map<String, Object> m = new LinkedHashMap<>();
        // Everything is free now: "active" stays true so apps built while Premium existed unlock it all too.
        boolean active = true;
        m.put("visible", false);
        m.put("active", active);
        m.put("until", null);
        m.put("daysLeft", 0);
        m.put("aura", u.getAvatarAura());
        m.put("auras", AURAS);
        m.put("effects", EFFECTS.keySet());
        m.put("effectsLeft", active ? effectsLeft(u.getId()) : 0);
        m.put("nudgesLeft", active ? nudgesLeft(u.getId()) : 0);
        m.put("nudges", NUDGES.entrySet().stream().map(e -> Map.of("key", e.getKey(), "text", e.getValue())).toList());
        m.put("plans", PLANS.stream().map(p -> Map.of("code", p.code(), "days", p.days(), "label", p.label(), "price", price(p))).toList());
        m.put("whatsapp", whatsapp());
        m.put("flow", freeFor(u.getId()) ? "FREE" : "PAID");
        m.put("pending", requests.findFirstByUserIdAndStatusOrderByIdDesc(u.getId(), "PENDING")
                .map(r -> Map.of("id", r.getId(), "plan", r.getPlan(), "price", r.getPrice())).orElse(null));
        m.put("ads", adsOn());
        m.put("limits", Map.of(
                "exploreQuestions", setting(EXPLORE_QUESTIONS, 20),
                "assistantMessages", setting(ASSISTANT_MESSAGES, 60),
                "effectsPerDay", setting(EFFECTS_PER_DAY, 5),
                "nudgesPerDay", setting(NUDGES_PER_DAY, 5)));
        return m;
    }
}
