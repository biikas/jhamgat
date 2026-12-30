package np.groupexpenses.game;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.RequiredArgsConstructor;
import lombok.Setter;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.common.Auth;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;

import java.time.Instant;
import java.time.LocalDate;
import java.util.*;

/**
 * "Aaja ko Jhamgat": the same puzzle for everyone each day (Nepal time), a ranking ("312th of 1,840"), a streak and
 * points. Also daily play tokens for games that are limited per day (the word ladder: 5 a day).
 */
@RestController
@RequestMapping("/api")
@RequiredArgsConstructor
public class DailyController {
    /** Daily games and how many puzzles the app has for each (the puzzle number is picked from the date). */
    // SUDOKU: the 200 "medium" puzzles in the app (assets/games/sudoku.json). SEEDHI stays for 0.1.40 test builds.
    static final Map<String, Integer> DAILY = Map.of("AKSHAR", 1270, "SEEDHI", 400, "SUDOKU", 200);
    static final Set<String> TOKEN_GAMES = Set.of("SEEDHI", "SUDOKU");

    private final DailyRepo results;
    private final TokenRepo tokens;
    private final PointsService points;
    private final np.groupexpenses.user.UserLookup lookup;

    @Value("${app.games.tokens-per-day:${GAME_TOKENS_PER_DAY:5}}")
    private int tokensPerDay;

    @Entity(name = "DailyResult")
    @Table(name = "daily_result")
    @Getter @Setter @NoArgsConstructor
    public static class DailyResult {
        @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
        private Long id;
        @Column(name = "play_day")
        private LocalDate day;
        @Column(length = 16)
        private String game;
        private Long userId;
        private int hints;
        private int seconds;
        private Instant createdAt = Instant.now();
    }

    @Entity(name = "GameTokenUse")
    @Table(name = "game_token_use")
    @Getter @Setter @NoArgsConstructor
    public static class GameTokenUse {
        @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
        private Long id;
        @Column(name = "play_day")
        private LocalDate day;
        @Column(length = 16)
        private String game;
        private Long userId;
        private int used;
    }

    public interface DailyRepo extends JpaRepository<DailyResult, Long> {
        Optional<DailyResult> findByDayAndGameAndUserId(LocalDate day, String game, Long userId);
        long countByDayAndGame(LocalDate day, String game);
        @Query("select count(r) from DailyResult r where r.day = :day and r.game = :game and (r.hints < :hints or (r.hints = :hints and r.seconds < :seconds))")
        long countAhead(@Param("day") LocalDate day, @Param("game") String game, @Param("hints") int hints, @Param("seconds") int seconds);
        List<DailyResult> findTop60ByUserIdAndGameOrderByDayDesc(Long userId, String game);
        List<DailyResult> findTop10ByDayAndGameOrderByHintsAscSecondsAscIdAsc(LocalDate day, String game);
    }

    public interface TokenRepo extends JpaRepository<GameTokenUse, Long> {
        Optional<GameTokenUse> findByDayAndGameAndUserId(LocalDate day, String game, Long userId);
    }

    record Result(Integer hints, Integer seconds) {}

    static LocalDate today() {
        return LocalDate.now(PointsService.NEPAL);
    }

    /** Same number for everyone today; never the same as yesterday. */
    static int puzzleFor(String game, LocalDate day) {
        int n = DAILY.get(game);
        long h = day.toEpochDay() * 2654435761L + game.hashCode();
        return (int) Math.floorMod(h, (long) n) + 1;
    }

    @GetMapping("/daily")
    public Map<String, Object> today(@Auth Long me) {
        LocalDate d = today();
        Map<String, Object> out = new LinkedHashMap<>();
        out.put("day", d.toString());
        for (String g : DAILY.keySet()) out.put(g, view(me, g, d));
        return out;
    }

    @PostMapping("/daily/{game}")
    @Transactional
    public Map<String, Object> finish(@Auth Long me, @PathVariable String game, @RequestBody Result in) {
        if (!DAILY.containsKey(game)) throw ApiException.bad("GAME", "Unknown daily game.");
        LocalDate d = today();
        int hints = Math.max(0, Math.min(99, in.hints() == null ? 0 : in.hints()));
        int seconds = Math.max(3, Math.min(24 * 3600, in.seconds() == null ? 600 : in.seconds()));
        if (results.findByDayAndGameAndUserId(d, game, me).isEmpty()) {
            DailyResult r = new DailyResult();
            r.setDay(d);
            r.setGame(game);
            r.setUserId(me);
            r.setHints(hints);
            r.setSeconds(seconds);
            results.save(r);
            // Points: 30 for solving, +20 with no hints, +10 for a streak of 3 days or more. Once a day per game.
            int streak = streak(me, game, d);
            points.add(me, 30 + (hints == 0 ? 20 : 0) + (streak >= 3 ? 10 : 0), "DAILY", game + ":" + d);
        }
        return view(me, game, d);
    }

    private Map<String, Object> view(Long me, String game, LocalDate d) {
        Map<String, Object> v = new LinkedHashMap<>();
        v.put("puzzle", puzzleFor(game, d));
        long total = results.countByDayAndGame(d, game);
        v.put("players", total);
        Optional<DailyResult> mine = results.findByDayAndGameAndUserId(d, game, me);
        v.put("done", mine.isPresent());
        mine.ifPresent(r -> {
            v.put("hints", r.getHints());
            v.put("seconds", r.getSeconds());
            v.put("rank", results.countAhead(d, game, r.getHints(), r.getSeconds()) + 1);
        });
        v.put("streak", streak(me, game, d));
        List<Map<String, Object>> top = new ArrayList<>();
        for (DailyResult r : results.findTop10ByDayAndGameOrderByHintsAscSecondsAscIdAsc(d, game)) {
            top.add(Map.of("user", lookup.summary(r.getUserId()), "hints", r.getHints(), "seconds", r.getSeconds(), "me", r.getUserId().equals(me)));
        }
        v.put("top", top);
        return v;
    }

    /** Days in a row with a solved daily, counting today if solved, else up to yesterday. */
    int streak(Long me, String game, LocalDate d) {
        Set<LocalDate> days = new HashSet<>();
        for (DailyResult r : results.findTop60ByUserIdAndGameOrderByDayDesc(me, game)) days.add(r.getDay());
        LocalDate at = days.contains(d) ? d : d.minusDays(1);
        int n = 0;
        while (days.contains(at)) {
            n++;
            at = at.minusDays(1);
        }
        return n;
    }

    // ------------------------------------------------------------------ daily tokens

    @GetMapping("/games/tokens")
    public Map<String, Object> tokens(@Auth Long me) {
        Map<String, Object> out = new LinkedHashMap<>();
        for (String g : TOKEN_GAMES) out.put(g, tokenView(me, g));
        return out;
    }

    /** Spends one of today's tokens to start a game. 409 NO_TOKENS when they're used up (back at midnight, Nepal time). */
    @PostMapping("/games/tokens/{game}/use")
    @Transactional
    public Map<String, Object> use(@Auth Long me, @PathVariable String game) {
        if (!TOKEN_GAMES.contains(game)) throw ApiException.bad("GAME", "Unknown game.");
        LocalDate d = today();
        GameTokenUse t = tokens.findByDayAndGameAndUserId(d, game, me).orElseGet(() -> {
            GameTokenUse n = new GameTokenUse();
            n.setDay(d);
            n.setGame(game);
            n.setUserId(me);
            return n;
        });
        if (t.getUsed() >= tokensPerDay)
            throw ApiException.conflict("NO_TOKENS", "You've used today's " + tokensPerDay + " plays. New ones arrive at midnight.");
        t.setUsed(t.getUsed() + 1);
        tokens.save(t);
        return tokenView(me, game);
    }

    private Map<String, Object> tokenView(Long me, String game) {
        int used = tokens.findByDayAndGameAndUserId(today(), game, me).map(GameTokenUse::getUsed).orElse(0);
        return Map.of("left", Math.max(0, tokensPerDay - used), "max", tokensPerDay);
    }
}
