package np.groupexpenses.admin;

import jakarta.persistence.EntityManager;
import lombok.RequiredArgsConstructor;
import org.hibernate.query.NativeQuery;
import org.hibernate.type.StandardBasicTypes;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Controller;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;

import java.time.*;
import java.time.format.TextStyle;
import java.util.*;
import java.util.stream.Collectors;

/**
 * Insights for planning: when people use the app, which features they use, who uses each most, which screens they
 * spend time on and leave the app from, who uninstalled, and how many new people stay.
 * Everything is read from tables the app already writes, plus app_screen_visit and app_uninstall.
 */
@Controller
@RequestMapping("/admin/insights")
@RequiredArgsConstructor
@Transactional(readOnly = true)
public class AdminInsightsController {
    private final EntityManager em;

    @Value("${app.admin.zone:Asia/Kathmandu}")
    private String zoneName;

    /** A feature and the SQL listing who did it when (columns uid, ts). */
    record Feature(String key, String label, String sql) {}

    static final List<Feature> FEATURES = List.of(
            new Feature("chat", "Chat messages", "select sender_id uid, created_at ts from message where sender_id is not null and kind = 'TEXT'"),
            new Feature("media", "Photos, videos & voice in chat", "select sender_id uid, created_at ts from message where sender_id is not null and kind in ('IMAGE','VIDEO','VOICE')"),
            new Feature("bills", "Bills added", "select author_id uid, created_at ts from expense"),
            new Feature("payments", "Payments recorded", "select created_by uid, created_at ts from payment_claim"),
            new Feature("plans", "Plans created", "select organiser_id uid, created_at ts from outing"),
            new Feature("rsvp", "Plan replies (going / not)", "select user_id uid, updated_at ts from rsvp"),
            new Feature("groups", "Groups created", "select created_by uid, created_at ts from friend_group where kind = 'GROUP'"),
            new Feature("personal", "Personal money entries", "select owner_id uid, created_at ts from personal_transaction"),
            new Feature("explore", "AI place finder", "select user_id uid, created_at ts from explore_query"),
            new Feature("assistant", "Assistant (reminders)", "select user_id uid, created_at ts from assistant_turn where role = 'user'"),
            new Feature("posts", "Community posts", "select author_id uid, created_at ts from post"),
            new Feature("comments", "Community comments", "select author_id uid, created_at ts from post_comment"),
            new Feature("feed", "Community posts viewed", "select user_id uid, created_at ts from post_view"),
            new Feature("stories", "Stories posted", "select author_id uid, created_at ts from story"),
            new Feature("games", "Games started", "select created_by uid, created_at ts from game"),
            new Feature("calls", "Calls made", "select caller_id uid, created_at ts from call_log"));

    /** Friendly names for app screens (route patterns the app reports). */
    static final Map<String, String> SCREEN_NAMES = Map.ofEntries(
            Map.entry("/welcome", "Welcome (signed out)"),
            Map.entry("/login/phone", "Sign in: phone number"),
            Map.entry("/login/otp", "Sign in: SMS code"),
            Map.entry("/recovery", "Account recovery"),
            Map.entry("/setup/profile", "Setup: name"),
            Map.entry("/setup/permissions", "Setup: permissions"),
            Map.entry("/setup/avatar", "Setup: photo / avatar"),
            Map.entry("/profile/avatar", "Change photo / avatar"),
            Map.entry("/join", "Join with a code"),
            Map.entry("/join/:code", "Invite preview"),
            Map.entry("/explore", "Explore tab (home)"),
            Map.entry("/groups", "Chats tab"),
            Map.entry("/home", "Community tab"),
            Map.entry("/money", "Money tab"),
            Map.entry("/activity", "Notifications (bell)"),
            Map.entry("/games", "Games hub"),
            Map.entry("/offline", "Offline screen"),
            Map.entry("/games/:id", "Playing a game"),
            Map.entry("/profile", "Profile"),
            Map.entry("/community", "Community"),
            Map.entry("/search", "Search"),
            Map.entry("/explore/saved", "Saved places"),
            Map.entry("/explore/place/:id", "A place (Explore)"),
            Map.entry("/groups-new", "New group"),
            Map.entry("/chats/new", "New chat"),
            Map.entry("/assistant", "Assistant"),
            Map.entry("/chats/new-group", "New group chat"),
            Map.entry("/calls/new", "New call"),
            Map.entry("/profile/business", "Business page"),
            Map.entry("/people/:id", "Someone's profile"),
            Map.entry("/groups/:id", "A chat / group"),
            Map.entry("/groups/:id/edit", "Edit group"),
            Map.entry("/groups/:id/invite", "Invite to group"),
            Map.entry("/groups/:id/members", "Group members"),
            Map.entry("/groups/:id/add", "Add to group"),
            Map.entry("/call", "On a call"),
            Map.entry("/groups/:id/settings", "Group settings"),
            Map.entry("/groups/:id/restricted", "Group (restricted)"),
            Map.entry("/groups/:id/outings/new", "New plan"),
            Map.entry("/posts/new", "New community post"),
            Map.entry("/posts/:id", "A community post"),
            Map.entry("/outings/:id", "A plan"),
            Map.entry("/outings/:id/edit", "Edit plan"),
            Map.entry("/outings/:id/repeat", "Repeat plan"),
            Map.entry("/outings/:id/discussion", "Plan discussion"),
            Map.entry("/outings/:id/summary", "Plan summary"),
            Map.entry("/expenses/new", "Add a bill"),
            Map.entry("/expenses/:id", "A bill"),
            Map.entry("/expenses/:id/question", "Question on a bill"),
            Map.entry("/expenses/:id/edit", "Edit bill"),
            Map.entry("/expenses/:id/adjust", "Adjust bill"),
            Map.entry("/expenses/:id/pay", "Pay for a bill"),
            Map.entry("/expenses/:id/report", "Report a bill"),
            Map.entry("/expenses/:id/record", "Record a payment"),
            Map.entry("/expenses/:id/refund", "Refund"),
            Map.entry("/claims/:id", "A payment"),
            Map.entry("/profile/receiving", "Receiving accounts"),
            Map.entry("/profile/receiving/new", "Add receiving account"),
            Map.entry("/profile/receiving/:id/edit", "Edit receiving account"),
            Map.entry("/profile/notifications", "Notification settings"),
            Map.entry("/profile/privacy", "Privacy settings"),
            Map.entry("/profile/security", "Security settings"),
            Map.entry("/profile/sessions", "Signed-in devices"),
            Map.entry("/linked-devices", "Linked devices (web)"),
            Map.entry("/linked-devices/scan", "Scan web QR"),
            Map.entry("/profile/support", "Help & support"),
            Map.entry("/profile/export", "Export data"),
            Map.entry("/profile/delete", "Delete account"),
            Map.entry("/profile/later", "Later list"),
            Map.entry("/money/accounts/new", "Money: new account"),
            Map.entry("/money/accounts/:id", "Money: an account"),
            Map.entry("/money/check/:id", "Money: check balance"),
            Map.entry("/money/add", "Money: add entry"),
            Map.entry("/money/search", "Money: search"),
            Map.entry("/money/tx/:id", "Money: an entry"),
            Map.entry("/money/place", "Money: place"),
            Map.entry("/money/loans", "Money: loans"),
            Map.entry("/money/loans/new", "Money: new loan"),
            Map.entry("/money/loans/:id", "Money: a loan"),
            Map.entry("/money/owe", "Money: who owes"),
            Map.entry("/money/report", "Money: report"),
            Map.entry("/money/settings", "Money: settings"));

    record Act(long uid, Instant at) {}
    public record Bar(String label, long value, double pct, String note) {}
    public record Ranked(int rank, long userId, String name, long value, String note) {}
    public record FeatureRow(String key, String label, long actions, long users, long prevActions, String trend, boolean up,
                             double share, List<Ranked> top) {}
    public record ScreenRow(String screen, String name, long views, long users, long avgSeconds, long totalMinutes,
                            long closes, double closePct) {}
    public record UserRow(int rank, long userId, String name, long actions, int features, String topFeature,
                          Instant lastActive, long minutes) {}
    public record GoneRow(long userId, String name, Instant detectedAt, Instant installedAt, Instant lastActive, Instant backAt, String platform) {}
    public record Cohort(String week, long signups, long active7, double pct) {}
    public record Cell(int x, int y, double opacity, long value, String title) {}

    @GetMapping
    public String page(@RequestParam(defaultValue = "30") int days, Model model) {
        days = List.of(7, 30, 90).contains(days) ? days : 30;
        ZoneId z = ZoneId.of(zoneName);
        Instant now = Instant.now();
        Instant since = LocalDate.now(z).minusDays(days - 1L).atStartOfDay(z).toInstant();
        Instant prevSince = since.minus(Duration.ofDays(days));

        Map<Long, String> names = new HashMap<>();
        Set<Long> official = new HashSet<>();
        Map<Long, Instant> joined = new HashMap<>();
        for (Object[] r : rows("select id uid, display_name name, official off, created_at ts, deleted_at del from app_user",
                q -> q.addScalar("uid", StandardBasicTypes.LONG).addScalar("name", StandardBasicTypes.STRING)
                        .addScalar("off", StandardBasicTypes.BOOLEAN).addScalar("ts", StandardBasicTypes.INSTANT)
                        .addScalar("del", StandardBasicTypes.INSTANT), Map.of())) {
            long id = (Long) r[0];
            names.put(id, r[1] == null ? "User #" + id : (String) r[1]);
            if (Boolean.TRUE.equals(r[2]) || r[4] != null) official.add(id); // leave out Jhamgat itself and deleted accounts
            if (r[3] != null) joined.put(id, (Instant) r[3]);
        }

        // ---- Actions per feature ----
        Map<String, List<Act>> now_ = new LinkedHashMap<>();
        Map<String, Long> prev = new HashMap<>();
        List<Act> all = new ArrayList<>();
        for (Feature f : FEATURES) {
            List<Act> cur = new ArrayList<>();
            long p = 0;
            for (Act a : acts(f.sql(), prevSince)) {
                if (official.contains(a.uid())) continue;
                if (a.at().isBefore(since)) p++;
                else cur.add(a);
            }
            now_.put(f.key(), cur);
            prev.put(f.key(), p);
            all.addAll(cur);
        }
        long totalActions = all.size();
        List<FeatureRow> features = new ArrayList<>();
        for (Feature f : FEATURES) {
            List<Act> cur = now_.get(f.key());
            long users = cur.stream().map(Act::uid).distinct().count();
            long p = prev.get(f.key());
            String trend = p == 0 ? (cur.isEmpty() ? "–" : "new") : String.format("%+d%%", Math.round((cur.size() - p) * 100.0 / p));
            features.add(new FeatureRow(f.key(), f.label(), cur.size(), users, p, trend, cur.size() >= p,
                    totalActions == 0 ? 0 : cur.size() * 100.0 / totalActions, top(cur, names, 5)));
        }
        features.sort(Comparator.comparingLong(FeatureRow::actions).reversed());
        long maxFeature = features.stream().mapToLong(FeatureRow::actions).max().orElse(1);

        // ---- Screens (from the app's own reports) ----
        List<Object[]> visits = rows("select user_id uid, visit_key k, screen s, started_at ts, millis ms, closed_app c from app_screen_visit where started_at >= :since",
                q -> q.addScalar("uid", StandardBasicTypes.LONG).addScalar("k", StandardBasicTypes.STRING).addScalar("s", StandardBasicTypes.STRING)
                        .addScalar("ts", StandardBasicTypes.INSTANT).addScalar("ms", StandardBasicTypes.LONG).addScalar("c", StandardBasicTypes.BOOLEAN),
                Map.of("since", since));
        visits.removeIf(r -> official.contains((Long) r[0]));
        Map<String, long[]> sc = new HashMap<>(); // views, millis, closes
        Map<String, Set<Long>> scUsers = new HashMap<>();
        Map<String, Long> sessionMillis = new HashMap<>();
        Map<String, Integer> sessionScreens = new HashMap<>();
        Map<Long, Long> userMillis = new HashMap<>();
        long totalCloses = 0;
        for (Object[] r : visits) {
            String s = (String) r[2];
            long ms = (Long) r[4];
            boolean closed = Boolean.TRUE.equals(r[5]);
            long[] v = sc.computeIfAbsent(s, k -> new long[3]);
            v[0]++;
            v[1] += ms;
            if (closed) { v[2]++; totalCloses++; }
            scUsers.computeIfAbsent(s, k -> new HashSet<>()).add((Long) r[0]);
            String key = r[0] + "|" + r[1];
            if (!sessionMillis.containsKey(key)) all.add(new Act((Long) r[0], (Instant) r[3])); // each app open counts once on the busy-hours map
            sessionMillis.merge(key, ms, Long::sum);
            sessionScreens.merge(key, 1, Integer::sum);
            userMillis.merge((Long) r[0], ms, Long::sum);
        }
        final long closesAll = totalCloses;
        List<ScreenRow> screens = sc.entrySet().stream().map(e -> {
            long[] v = e.getValue();
            return new ScreenRow(e.getKey(), SCREEN_NAMES.getOrDefault(e.getKey(), e.getKey()), v[0], scUsers.get(e.getKey()).size(),
                    v[0] == 0 ? 0 : v[1] / v[0] / 1000, v[1] / 60000, v[2], closesAll == 0 ? 0 : v[2] * 100.0 / closesAll);
        }).sorted(Comparator.comparingLong(ScreenRow::totalMinutes).reversed()).toList();
        List<ScreenRow> exits = screens.stream().filter(s -> s.closes() > 0)
                .sorted(Comparator.comparingLong(ScreenRow::closes).reversed()).limit(12).toList();
        long sessions = sessionMillis.size();
        long avgSessionSec = sessions == 0 ? 0 : sessionMillis.values().stream().mapToLong(Long::longValue).sum() / sessions / 1000;
        double avgScreens = sessions == 0 ? 0 : sessionScreens.values().stream().mapToInt(Integer::intValue).average().orElse(0);
        long shortSessions = sessionMillis.values().stream().filter(ms -> ms < 10_000).count();

        // ---- When: weekday × hour heat map, by hour, by weekday, daily active people ----
        long[][] heat = new long[7][24];
        long[] byHour = new long[24];
        long[] byDay = new long[7];
        Map<LocalDate, Set<Long>> dailyUsers = new TreeMap<>();
        for (Act a : all) {
            ZonedDateTime t = a.at().atZone(z);
            int d = t.getDayOfWeek().getValue() % 7; // Sunday first, as in Nepal
            heat[d][t.getHour()]++;
            byHour[t.getHour()]++;
            byDay[d]++;
            dailyUsers.computeIfAbsent(t.toLocalDate(), k -> new HashSet<>()).add(a.uid());
        }
        long heatMax = Math.max(1, Arrays.stream(heat).flatMapToLong(Arrays::stream).max().orElse(1));
        String[] dayNames = new String[7];
        for (int i = 0; i < 7; i++) dayNames[i] = DayOfWeek.of(i == 0 ? 7 : i).getDisplayName(TextStyle.SHORT, Locale.ENGLISH);
        List<Cell> cells = new ArrayList<>();
        for (int d = 0; d < 7; d++)
            for (int h = 0; h < 24; h++)
                cells.add(new Cell(h, d, heat[d][h] == 0 ? 0.04 : 0.12 + 0.88 * heat[d][h] / heatMax, heat[d][h],
                        dayNames[d] + " " + hourLabel(h) + ": " + heat[d][h] + " actions"));
        int peakHour = argMax(byHour), quietHour = argMin(byHour, 8, 20), peakDay = argMax(byDay);
        long hourMax = Math.max(1, Arrays.stream(byHour).max().orElse(1));
        List<Bar> hours = new ArrayList<>();
        for (int h = 0; h < 24; h++) hours.add(new Bar(hourLabel(h), byHour[h], byHour[h] * 100.0 / hourMax, null));
        List<Bar> dailyActive = new ArrayList<>();
        long dauMax = 1;
        for (LocalDate d = LocalDate.ofInstant(since, z); !d.isAfter(LocalDate.now(z)); d = d.plusDays(1))
            dauMax = Math.max(dauMax, dailyUsers.getOrDefault(d, Set.of()).size());
        for (LocalDate d = LocalDate.ofInstant(since, z); !d.isAfter(LocalDate.now(z)); d = d.plusDays(1)) {
            long n = dailyUsers.getOrDefault(d, Set.of()).size();
            dailyActive.add(new Bar(d.getMonthValue() + "/" + d.getDayOfMonth(), n, n * 100.0 / dauMax, d.getDayOfWeek().getDisplayName(TextStyle.SHORT, Locale.ENGLISH)));
        }

        // ---- Last time each person was seen (sessions) ----
        Map<Long, Instant> lastSeen = new HashMap<>();
        for (Object[] r : rows("select user_id uid, max(last_seen_at) ts from auth_session group by user_id",
                q -> q.addScalar("uid", StandardBasicTypes.LONG).addScalar("ts", StandardBasicTypes.INSTANT), Map.of())) {
            if (r[1] != null) lastSeen.put((Long) r[0], (Instant) r[1]);
        }
        Set<Long> withPhone = new HashSet<>();
        for (Object[] r : rows("select distinct user_id uid from push_token", q -> q.addScalar("uid", StandardBasicTypes.LONG), Map.of()))
            withPhone.add((Long) r[0]);

        // ---- People ranked by everything they did ----
        Map<Long, Map<String, Long>> perUser = new HashMap<>();
        for (Feature f : FEATURES)
            for (Act a : now_.get(f.key())) perUser.computeIfAbsent(a.uid(), k -> new HashMap<>()).merge(f.label(), 1L, Long::sum);
        List<Map.Entry<Long, Map<String, Long>>> ordered = perUser.entrySet().stream()
                .sorted(Comparator.comparingLong((Map.Entry<Long, Map<String, Long>> e) -> e.getValue().values().stream().mapToLong(Long::longValue).sum()).reversed())
                .toList();
        List<UserRow> people = new ArrayList<>();
        int rank = 0;
        for (var e : ordered) {
            if (++rank > 30) break;
            long sum = e.getValue().values().stream().mapToLong(Long::longValue).sum();
            String topF = e.getValue().entrySet().stream().max(Map.Entry.comparingByValue()).map(Map.Entry::getKey).orElse("–");
            people.add(new UserRow(rank, e.getKey(), names.getOrDefault(e.getKey(), "#" + e.getKey()), sum, e.getValue().size(), topF,
                    lastSeen.get(e.getKey()), userMillis.getOrDefault(e.getKey(), 0L) / 60000));
        }

        // ---- Uninstalls and people drifting away ----
        List<GoneRow> gone = new ArrayList<>();
        for (Object[] r : rows("select user_id uid, detected_at ts, token_created_at made, back_at back, platform p from app_uninstall order by detected_at desc limit 200",
                q -> q.addScalar("uid", StandardBasicTypes.LONG).addScalar("ts", StandardBasicTypes.INSTANT).addScalar("made", StandardBasicTypes.INSTANT)
                        .addScalar("back", StandardBasicTypes.INSTANT).addScalar("p", StandardBasicTypes.STRING), Map.of())) {
            long id = (Long) r[0];
            if (official.contains(id)) continue;
            gone.add(new GoneRow(id, names.getOrDefault(id, "#" + id), (Instant) r[1], (Instant) r[2], lastSeen.get(id), (Instant) r[3], (String) r[4]));
        }
        long goneNotBack = gone.stream().filter(g -> g.backAt() == null).map(GoneRow::userId).distinct().count();
        Instant d14 = now.minus(Duration.ofDays(14));
        List<GoneRow> drifting = names.keySet().stream()
                .filter(id -> !official.contains(id))
                .filter(id -> lastSeen.get(id) == null || lastSeen.get(id).isBefore(d14))
                .map(id -> new GoneRow(id, names.get(id), null, joined.get(id), lastSeen.get(id), null, withPhone.contains(id) ? "yes" : "no"))
                .sorted(Comparator.comparing(GoneRow::lastActive, Comparator.nullsFirst(Comparator.naturalOrder())).reversed())
                .toList();
        long realUsers = names.keySet().stream().filter(id -> !official.contains(id)).count();
        long noPhone = names.keySet().stream().filter(id -> !official.contains(id) && !withPhone.contains(id)).count();
        long active1 = countSeen(lastSeen, official, LocalDate.now(z).atStartOfDay(z).toInstant());
        long active7 = countSeen(lastSeen, official, now.minus(Duration.ofDays(7)));
        long active30 = countSeen(lastSeen, official, now.minus(Duration.ofDays(30)));

        // ---- Do new people stay? Signups per week, and how many were seen in the last 7 days ----
        List<Cohort> cohorts = new ArrayList<>();
        LocalDate monday = LocalDate.now(z).with(DayOfWeek.MONDAY);
        for (int w = 7; w >= 0; w--) {
            Instant from = monday.minusWeeks(w).atStartOfDay(z).toInstant(), to = monday.minusWeeks(w - 1L).atStartOfDay(z).toInstant();
            List<Long> ids = joined.entrySet().stream().filter(e -> !official.contains(e.getKey()))
                    .filter(e -> !e.getValue().isBefore(from) && e.getValue().isBefore(to)).map(Map.Entry::getKey).toList();
            long stayed = ids.stream().filter(id -> lastSeen.get(id) != null && lastSeen.get(id).isAfter(now.minus(Duration.ofDays(7)))).count();
            cohorts.add(new Cohort("Week of " + monday.minusWeeks(w).getMonthValue() + "/" + monday.minusWeeks(w).getDayOfMonth(),
                    ids.size(), stayed, ids.isEmpty() ? 0 : stayed * 100.0 / ids.size()));
        }

        // ---- Plain-language takeaways ----
        List<String> tips = new ArrayList<>();
        if (totalActions > 0) {
            tips.add("Busiest time: " + DayOfWeek.of(peakDay == 0 ? 7 : peakDay).getDisplayName(TextStyle.FULL, Locale.ENGLISH) + "s around " + hourLabel(peakHour) + ". Send broadcasts, posts and updates just before then; quietest daytime hour (8 am–8 pm) is "
                    + hourLabel(quietHour) + ".");
            FeatureRow best = features.get(0);
            tips.add("Most used: " + best.label() + " (" + Math.round(best.share()) + "% of everything people did, by " + best.users() + " people).");
            List<String> unused = features.stream().filter(f -> f.users() <= Math.max(1, realUsers / 20)).map(FeatureRow::label).toList();
            if (!unused.isEmpty()) tips.add("Barely used (by 5% of people or fewer): " + String.join(", ", unused)
                    + ". Either make them easier to find (home tab, a tip in the Jhamgat chat) or drop them.");
            features.stream().filter(f -> f.prevActions() >= 10 && f.actions() < f.prevActions() * 0.6).forEach(f ->
                    tips.add(f.label() + " fell " + f.trend() + " versus the period before. Worth a look."));
            features.stream().filter(f -> f.prevActions() >= 5 && f.actions() > f.prevActions() * 1.5).forEach(f ->
                    tips.add(f.label() + " grew " + f.trend() + ". People like it: give it more space."));
        }
        if (!exits.isEmpty()) {
            ScreenRow ex = exits.get(0);
            tips.add("Most app closes happen on " + ex.name() + " (" + Math.round(ex.closePct()) + "%). If that's not where a task naturally ends, people may be stuck there.");
        }
        if (sessions > 0 && shortSessions * 100 / sessions >= 30)
            tips.add(Math.round(shortSessions * 100.0 / sessions) + "% of app opens last under 10 seconds: people peek (probably at a notification) and leave.");
        if (realUsers > 0) {
            tips.add(drifting.size() + " of " + realUsers + " people haven't opened the app in 14+ days. A friendly message in the Jhamgat chat or a new feature could bring them back.");
            if (noPhone > 0) tips.add(noPhone + " people can't get notifications (no phone registered: notifications off, uninstalled, or not opened since push was added).");
        }
        if (goneNotBack > 0) tips.add(goneNotBack + " people uninstalled and haven't come back.");
        if (visits.isEmpty()) tips.add("Screen time, app opens and where people close the app appear once people update to the app version that reports screens.");

        model.addAttribute("days", days);
        model.addAttribute("tips", tips);
        model.addAttribute("realUsers", realUsers);
        model.addAttribute("active1", active1);
        model.addAttribute("active7", active7);
        model.addAttribute("active30", active30);
        model.addAttribute("totalActions", totalActions);
        model.addAttribute("sessions", sessions);
        model.addAttribute("avgSession", fmtSeconds(avgSessionSec));
        model.addAttribute("avgScreens", String.format("%.1f", avgScreens));
        model.addAttribute("features", features);
        model.addAttribute("maxFeature", Math.max(1, maxFeature));
        model.addAttribute("screens", screens);
        model.addAttribute("exits", exits);
        model.addAttribute("cells", cells);
        model.addAttribute("dayNames", dayNames);
        model.addAttribute("hours", hours);
        model.addAttribute("dailyActive", dailyActive);
        model.addAttribute("peak", dayNames[peakDay] + " · " + hourLabel(peakHour));
        model.addAttribute("people", people);
        model.addAttribute("gone", gone);
        model.addAttribute("goneNotBack", goneNotBack);
        model.addAttribute("drifting", drifting.stream().limit(60).toList());
        model.addAttribute("driftingCount", drifting.size());
        model.addAttribute("noPhone", noPhone);
        model.addAttribute("cohorts", cohorts);
        return "admin/insights";
    }

    // ---- helpers ----

    private List<Act> acts(String sql, Instant since) {
        List<Act> out = new ArrayList<>();
        for (Object[] r : rows("select x.uid, x.ts from (" + sql + ") x where x.ts >= :since and x.uid is not null",
                q -> q.addScalar("uid", StandardBasicTypes.LONG).addScalar("ts", StandardBasicTypes.INSTANT), Map.of("since", since))) {
            if (r[1] != null) out.add(new Act((Long) r[0], (Instant) r[1]));
        }
        return out;
    }

    @SuppressWarnings({"unchecked", "rawtypes"})
    private List<Object[]> rows(String sql, java.util.function.UnaryOperator<NativeQuery> scalars, Map<String, ?> params) {
        NativeQuery q = scalars.apply(em.createNativeQuery(sql).unwrap(NativeQuery.class));
        params.forEach(q::setParameter);
        List<Object[]> out = new ArrayList<>();
        for (Object o : q.getResultList()) out.add(o instanceof Object[] a ? a : new Object[]{o});
        return out;
    }

    private static List<Ranked> top(List<Act> acts, Map<Long, String> names, int n) {
        Map<Long, Long> c = acts.stream().collect(Collectors.groupingBy(Act::uid, Collectors.counting()));
        List<Ranked> out = new ArrayList<>();
        int i = 0;
        for (var e : c.entrySet().stream().sorted(Map.Entry.<Long, Long>comparingByValue().reversed()).limit(n).toList())
            out.add(new Ranked(++i, e.getKey(), names.getOrDefault(e.getKey(), "#" + e.getKey()), e.getValue(), null));
        return out;
    }

    private static long countSeen(Map<Long, Instant> lastSeen, Set<Long> skip, Instant after) {
        return lastSeen.entrySet().stream().filter(e -> !skip.contains(e.getKey()) && e.getValue().isAfter(after)).count();
    }

    static String hourLabel(int h) {
        return (h % 12 == 0 ? 12 : h % 12) + (h < 12 ? " am" : " pm");
    }

    private static int argMax(long[] a) {
        int b = 0;
        for (int i = 1; i < a.length; i++) if (a[i] > a[b]) b = i;
        return b;
    }

    private static int argMin(long[] a, int from, int to) {
        int b = from;
        for (int i = from; i <= to; i++) if (a[i] < a[b]) b = i;
        return b;
    }

    private static String fmtSeconds(long s) {
        return s < 60 ? s + " s" : (s / 60) + " min " + (s % 60) + " s";
    }
}
