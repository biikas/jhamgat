package np.groupexpenses.game;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.game.GameEntities.PointsEntry;
import np.groupexpenses.game.GameEntities.PointsRepository;
import np.groupexpenses.group.Membership;
import np.groupexpenses.group.MembershipRepository;
import np.groupexpenses.user.User;
import np.groupexpenses.user.UserRepository;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.*;
import java.time.temporal.TemporalAdjusters;
import java.util.*;

/**
 * Points: earned by playing (wins, levels, daily streak, daily quests), spent on rewards. The balance is earned minus
 * spent; leaderboards count only what was earned, so spending never drops anyone's rank. Never bought or cashed out.
 */
@Service
@RequiredArgsConstructor
public class PointsService {
    public static final ZoneId NEPAL = ZoneId.of("Asia/Kathmandu");
    static final int MAX_AI_WINS_A_DAY = 10;
    static final int MAX_GAME_WINS_A_DAY = 10;
    static final int MAX_REPLAYS_A_DAY = 10;
    static final int MAX_LEVELS_A_DAY = 30;

    private final PointsRepository points;
    private final UserRepository users;
    private final MembershipRepository memberships;
    private final np.groupexpenses.explore.ExploreEntities.ExploreQueryRepository explore;
    private final np.groupexpenses.expense.Repos.ExpenseRepository expenses;

    public static Instant startOfToday() {
        return LocalDate.now(NEPAL).atStartOfDay(NEPAL).toInstant();
    }

    /** The week runs Sunday to Saturday (Nepal time), so the weekly board resets on Saturday night. */
    public static Instant startOfWeek() {
        return LocalDate.now(NEPAL).with(TemporalAdjusters.previousOrSame(DayOfWeek.SUNDAY)).atStartOfDay(NEPAL).toInstant();
    }

    public void add(Long userId, int pts, String reason, String ref) {
        if (pts == 0) return;
        PointsEntry e = new PointsEntry();
        e.setUserId(userId);
        e.setPoints(pts);
        e.setReason(reason);
        e.setRef(ref);
        points.save(e);
    }

    int countToday(Long userId, String reason) {
        return (int) points.countByUserIdAndReasonAndCreatedAtAfter(userId, reason, startOfToday());
    }

    // ------------------------------------------------------------------ quests and streak

    record Quest(String key, String title, int points, String where) {}

    static final List<Quest> QUESTS = List.of(
            new Quest("ai", "Win a game against the computer", 40, "Any game"),
            new Quest("friend", "Finish a game with a friend", 60, "Any chat"),
            new Quest("explore", "Ask Explore about a place", 20, "Explore tab"),
            new Quest("bill", "Add a bill", 20, "Money or a chat"));

    int progress(User u, String key) {
        Instant today = startOfToday();
        return switch (key) {
            case "ai" -> countToday(u.getId(), "AI_WIN");
            case "friend" -> countToday(u.getId(), "GAME_WIN") + countToday(u.getId(), "GAME_PLAYED");
            case "explore" -> (int) Math.min(1, explore.countByUserIdAndCreatedAtAfter(u.getId(), today));
            case "bill" -> (int) Math.min(1, expenses.countByAuthorIdAndCreatedAtAfter(u.getId(), today));
            default -> 0;
        };
    }

    static int target(String key) {
        return 1;
    }

    /** Pays out finished quests (once a day each) and the daily streak. Called whenever the games screen opens. */
    @Transactional
    public void settleDaily(User u) {
        LocalDate today = LocalDate.now(NEPAL);
        if (!today.equals(u.getStreakDate())) {
            u.setStreakDays(today.minusDays(1).equals(u.getStreakDate()) ? u.getStreakDays() + 1 : 1);
            u.setStreakDate(today);
            users.save(u);
            add(u.getId(), 10, "STREAK", today.toString());
        }
        for (Quest q : QUESTS) {
            String ref = q.key() + ":" + today;
            if (progress(u, q.key()) >= target(q.key()) && !points.existsByUserIdAndReasonAndRef(u.getId(), "QUEST", ref)) {
                add(u.getId(), q.points(), "QUEST", ref);
            }
        }
        grantChampion(u);
    }

    /** Last week's #1 (with points) in any of their groups gets the Champion frame for good. */
    void grantChampion(User u) {
        if (u.owned().contains("frame-champion")) return;
        Instant to = startOfWeek(), from = to.minus(Duration.ofDays(7));
        for (Membership m : memberships.findByUserId(u.getId())) {
            if (m.getStatus() != Membership.Status.ACTIVE) continue;
            List<Long> ids = memberships.findByGroupIdAndStatus(m.getGroupId(), Membership.Status.ACTIVE).stream().map(Membership::getUserId).toList();
            if (ids.size() < 2) continue;
            Long best = null;
            long bestPts = 0;
            for (Object[] r : points.earnedByUsersBetween(from, to, ids)) {
                long p = ((Number) r[1]).longValue();
                if (p > bestPts) { bestPts = p; best = (Long) r[0]; }
            }
            if (u.getId().equals(best)) {
                own(u, "frame-champion");
                return;
            }
        }
    }

    void own(User u, String id) {
        Set<String> o = u.owned();
        if (o.add(id)) {
            u.setOwnedItems(String.join(",", o));
            users.save(u);
        }
    }

    public boolean owns(User u, Catalog.Item i) {
        if (Catalog.free(i) || u.owned().contains(i.id())) return true;
        if (i.unlock() != null && i.unlock().startsWith("trek:")) return u.getTrekLevel() >= Integer.parseInt(i.unlock().substring(5));
        return false;
    }

    // ------------------------------------------------------------------ the player's page

    public Map<String, Object> me(User u) {
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("balance", points.balance(u.getId()));
        m.put("week", points.earnedSince(u.getId(), startOfWeek()));
        m.put("all", points.earnedSince(u.getId(), Instant.EPOCH));
        m.put("trekLevel", u.getTrekLevel());
        m.put("streak", u.getStreakDays());
        m.put("frame", u.getAvatarFrame());
        m.put("nameStyle", u.getNameStyle());
        List<Map<String, Object>> qs = new ArrayList<>();
        for (Quest q : QUESTS) {
            int p = Math.min(progress(u, q.key()), target(q.key()));
            qs.add(Map.of("key", q.key(), "title", q.title(), "points", q.points(), "where", q.where(), "progress", p, "target", target(q.key()),
                    "done", p >= target(q.key())));
        }
        m.put("quests", qs);
        List<Map<String, Object>> items = new ArrayList<>();
        for (Catalog.Item i : Catalog.ITEMS) {
            Map<String, Object> x = new LinkedHashMap<>();
            x.put("id", i.id());
            x.put("kind", i.kind());
            x.put("name", i.name());
            x.put("price", i.price());
            x.put("rarity", i.rarity());
            x.put("owned", owns(u, i));
            x.put("lock", i.unlock() == null ? null : i.unlock().equals("champion") ? "Finish a week as #1 in any group" : "Reach level " + i.unlock().substring(5) + " on the trek");
            x.put("equipped", i.id().equals(u.getAvatarFrame() == null ? "frame-none" : u.getAvatarFrame())
                    || i.id().equals(u.getNameStyle() == null ? "name-none" : u.getNameStyle()));
            items.add(x);
        }
        m.put("items", items);
        m.put("history", points.findTop30ByUserIdOrderByIdDesc(u.getId()).stream()
                .map(e -> Map.of("points", e.getPoints(), "reason", e.getReason(), "at", e.getCreatedAt())).toList());
        return m;
    }

    // ------------------------------------------------------------------ claims from solo play

    @Transactional
    public void aiWin(User u, String game, String level) {
        int pts = switch (level == null ? "" : level) {
            case "easy" -> 10;
            case "medium" -> 20;
            case "hard" -> 40;
            default -> throw ApiException.bad("LEVEL", "Unknown level.");
        };
        if (countToday(u.getId(), "AI_WIN") >= MAX_AI_WINS_A_DAY) return; // still counts as a win, just no more points today
        add(u.getId(), pts, "AI_WIN", game + ":" + level);
    }

    /**
     * A word-puzzle (Akshar) level cleared. The next level moves progress on (trekLevel); the first
     * MAX_LEVELS_A_DAY new levels a day earn points, later ones still count. Replays earn a little, a few times a day.
     */
    @Transactional
    public Map<String, Object> level(User u, int level, int stars) {
        stars = Math.max(1, Math.min(3, stars));
        int pts;
        if (level == u.getTrekLevel()) {
            pts = countToday(u.getId(), "LEVEL") < MAX_LEVELS_A_DAY ? 10 + 5 * stars : 0;
            if (pts > 0) add(u.getId(), pts, "LEVEL", String.valueOf(level));
            u.setTrekLevel(level + 1);
            users.save(u);
        } else if (level < u.getTrekLevel() && level >= 1 && countToday(u.getId(), "LEVEL_REPLAY") < MAX_REPLAYS_A_DAY) {
            pts = 5;
            add(u.getId(), pts, "LEVEL_REPLAY", String.valueOf(level));
        } else {
            pts = 0;
        }
        settleDaily(u);
        return Map.of("points", pts, "trekLevel", u.getTrekLevel());
    }

    @Transactional
    public void spend(User u, int price, String reason, String ref) {
        if (points.balance(u.getId()) < price) throw ApiException.bad("POINTS", "Not enough points yet. Win a few games first.");
        add(u.getId(), -price, reason, ref);
    }

    @Transactional
    public void unlock(User u, String id) {
        Catalog.Item i = Catalog.BY_ID.get(id);
        if (i == null) throw ApiException.notFound("Reward");
        if (owns(u, i)) return;
        if (i.unlock() != null) throw ApiException.bad("LOCKED", "This one can't be bought: it's earned by finishing a week as #1 in a group.");
        spend(u, i.price(), "UNLOCK", id);
        own(u, id);
        if ("FRAME".equals(i.kind()) || "NAME".equals(i.kind())) equip(u, id);
    }

    @Transactional
    public void equip(User u, String id) {
        Catalog.Item i = Catalog.BY_ID.get(id);
        if (i == null) throw ApiException.notFound("Reward");
        if (!owns(u, i)) throw ApiException.bad("LOCKED", "Unlock it first.");
        String v = id.endsWith("-none") ? null : id;
        if ("FRAME".equals(i.kind())) u.setAvatarFrame(v);
        else if ("NAME".equals(i.kind())) u.setNameStyle(v);
        users.save(u);
    }

    /** A finished game with friends: winners +50 (Callbreak +60), everyone else who played +10. A few times a day. */
    @Transactional
    public void gameFinished(Long gameId, String kind, List<Long> humans, Set<Long> winners) {
        boolean friends = humans.size() >= 2;
        for (Long id : humans) {
            boolean won = winners.contains(id);
            String reason = !friends ? (won ? "AI_WIN" : "GAME_PLAYED_BOTS") : won ? "GAME_WIN" : "GAME_PLAYED";
            if (points.existsByUserIdAndReasonAndRef(id, reason, "game:" + gameId)) continue;
            if (countToday(id, reason) >= MAX_GAME_WINS_A_DAY) continue;
            int pts = !friends ? (won ? 20 : 0) : won ? ("CALLBREAK".equals(kind) ? 60 : 50) : 10;
            add(id, pts, reason, "game:" + gameId);
        }
    }

    // ------------------------------------------------------------------ leaderboards

    public Map<String, Object> leaderboard(Long me, String scope, Long groupId, String period) {
        Instant since = "all".equals(period) ? Instant.EPOCH : startOfWeek();
        Map<Long, Long> earned = new HashMap<>();
        Set<Long> pool;
        if ("all".equals(scope)) {
            pool = null;
            for (Object[] r : points.earnedByUser(since)) earned.put((Long) r[0], ((Number) r[1]).longValue());
        } else {
            pool = new LinkedHashSet<>();
            pool.add(me);
            if ("group".equals(scope)) {
                if (groupId == null || memberships.findByGroupIdAndUserId(groupId, me).filter(x -> x.getStatus() == Membership.Status.ACTIVE).isEmpty())
                    throw ApiException.forbidden("You're not in that group.");
                memberships.findByGroupIdAndStatus(groupId, Membership.Status.ACTIVE).forEach(x -> pool.add(x.getUserId()));
            } else {
                for (Membership m : memberships.findByUserId(me)) {
                    if (m.getStatus() != Membership.Status.ACTIVE) continue;
                    memberships.findByGroupIdAndStatus(m.getGroupId(), Membership.Status.ACTIVE).forEach(x -> pool.add(x.getUserId()));
                }
            }
            for (Object[] r : points.earnedByUsers(since, pool)) earned.put((Long) r[0], ((Number) r[1]).longValue());
            for (Long id : pool) earned.putIfAbsent(id, 0L);
        }
        Map<Long, User> people = new HashMap<>();
        users.findAllById(earned.keySet()).forEach(u -> people.put(u.getId(), u));
        List<Map.Entry<Long, Long>> rows = earned.entrySet().stream()
                .filter(e -> people.containsKey(e.getKey()) && people.get(e.getKey()).getDeletedAt() == null && !people.get(e.getKey()).isOfficial())
                .sorted(Map.Entry.<Long, Long>comparingByValue().reversed().thenComparing(Map.Entry.comparingByKey())).toList();
        List<Map<String, Object>> out = new ArrayList<>();
        int myRank = 0;
        long mine = earned.getOrDefault(me, 0L);
        // Equal points share a rank (1, 2, 2, 4), so a tie never looks like a loss.
        int rank = 0;
        long prev = Long.MIN_VALUE;
        for (int i = 0; i < rows.size(); i++) {
            var e = rows.get(i);
            if (e.getValue() != prev) {
                rank = i + 1;
                prev = e.getValue();
            }
            if (e.getKey().equals(me)) myRank = rank;
            if (i < 50) out.add(row(rank, people.get(e.getKey()), e.getValue()));
        }
        if (myRank == 0) myRank = rows.size() + 1;
        Map<String, Object> res = new LinkedHashMap<>();
        res.put("rows", out);
        res.put("me", row(myRank, users.findById(me).orElseThrow(), mine));
        res.put("resetsAt", startOfWeek().plus(Duration.ofDays(7)));
        return res;
    }

    private Map<String, Object> row(int rank, User u, long pts) {
        return Map.of("rank", rank, "user", np.groupexpenses.user.UserSummary.of(u), "points", pts, "trekLevel", u.getTrekLevel());
    }
}
