package np.groupexpenses.game;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.common.Auth;
import np.groupexpenses.game.GameEntities.Game;
import np.groupexpenses.game.GameEntities.GameRepository;
import np.groupexpenses.support.SupportEntities.BlockRepository;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.context.request.async.DeferredResult;

import java.util.*;

/**
 * Quick match: "play someone now". People waiting for the same game are paired first come, first served; the app
 * gives up after ~20 s and offers the computer instead. A match belongs to no chat: only its two players see it, and
 * they can only send preset phrases and reactions (see {@link GameController#say}). One server, so the queue is in memory.
 */
@RestController
@RequestMapping("/api/match")
@RequiredArgsConstructor
public class MatchController {
    static final Set<String> KINDS = Set.of("CHESS", "LUDO");
    private static final long STALE_MS = 45_000;

    private final GameRepository games;
    private final GameController gamesApi;
    private final BlockRepository blocks;

    record Ticket(Long userId, String kind, Map<String, Object> config, Object state, long at) {}
    record Join(String kind, Map<String, Object> config, Object state) {}

    private final Object lock = new Object();
    private final Map<String, LinkedHashMap<Long, Ticket>> queues = new HashMap<>();
    private final Map<Long, DeferredResult<Map<String, Object>>> waiting = new HashMap<>();
    /** Matches made while someone wasn't long-polling: handed over on their next wait. */
    private final Map<Long, Long> matchedGame = new HashMap<>();

    @PostMapping
    public Map<String, Object> join(@Auth Long me, @RequestBody Join in) {
        if (in.kind() == null || !KINDS.contains(in.kind())) throw ApiException.bad("KIND", "Quick match is for Chess and Ludo.");
        if (in.state() == null) throw ApiException.bad("STATE", "Update Jhamgat to play.");
        Ticket partner;
        synchronized (lock) {
            matchedGame.remove(me);
            LinkedHashMap<Long, Ticket> q = queues.computeIfAbsent(in.kind(), k -> new LinkedHashMap<>());
            q.remove(me);
            long now = System.currentTimeMillis();
            q.values().removeIf(t -> now - t.at() > STALE_MS);
            partner = q.values().stream().filter(t -> !blocked(me, t.userId())).findFirst().orElse(null);
            if (partner == null) {
                q.put(me, new Ticket(me, in.kind(), in.config() == null ? Map.of() : in.config(), in.state(), now));
                return Map.of("matched", false, "waiting", q.size());
            }
            q.remove(partner.userId());
        }
        // The one who waited set up the board; who sits first is random (in chess, white).
        List<Long> order = new ArrayList<>(List.of(partner.userId(), me));
        Collections.shuffle(order);
        Game g = new Game();
        g.setGroupId(null);
        g.setPublicMatch(true);
        g.setKind(partner.kind());
        g.setCreatedBy(partner.userId());
        g.setConfig(write(partner.config()));
        g.setState(write(partner.state()));
        g.setStatus(Game.Status.ACTIVE);
        g = games.save(g);
        List<Map<String, Object>> seats = new ArrayList<>();
        for (Long u : order) seats.add(new LinkedHashMap<>(Map.of("userId", u)));
        Map<String, Object> mine = gamesApi.save(g, seats, me);
        Long id = g.getId();
        synchronized (lock) {
            DeferredResult<Map<String, Object>> w = waiting.remove(partner.userId());
            if (w == null || !w.setResult(Map.of("matched", true, "game", gamesApi.get(partner.userId(), id)))) matchedGame.put(partner.userId(), id);
        }
        return Map.of("matched", true, "game", mine);
    }

    /** Waits up to 20 s for a partner. */
    @GetMapping("/wait")
    public DeferredResult<Map<String, Object>> await(@Auth Long me) {
        DeferredResult<Map<String, Object>> r = new DeferredResult<>(20_000L, Map.of("matched", false));
        synchronized (lock) {
            Long done = matchedGame.remove(me);
            if (done != null) {
                r.setResult(Map.of("matched", true, "game", gamesApi.get(me, done)));
                return r;
            }
            boolean queued = queues.values().stream().anyMatch(q -> q.containsKey(me));
            if (!queued) {
                r.setResult(Map.of("matched", false, "queued", false));
                return r;
            }
            DeferredResult<Map<String, Object>> old = waiting.put(me, r);
            if (old != null) old.setResult(Map.of("matched", false));
        }
        r.onCompletion(() -> {
            synchronized (lock) {
                waiting.remove(me, r);
            }
        });
        // Keep the ticket fresh while the person is still looking.
        synchronized (lock) {
            for (LinkedHashMap<Long, Ticket> q : queues.values()) {
                Ticket t = q.get(me);
                if (t != null) q.put(me, new Ticket(t.userId(), t.kind(), t.config(), t.state(), System.currentTimeMillis()));
            }
        }
        return r;
    }

    /** Stops looking (the app plays the computer instead, or the person left). */
    @DeleteMapping
    public Map<String, Object> leave(@Auth Long me) {
        synchronized (lock) {
            queues.values().forEach(q -> q.remove(me));
            DeferredResult<Map<String, Object>> w = waiting.remove(me);
            if (w != null) w.setResult(Map.of("matched", false));
            Long done = matchedGame.remove(me);
            // Matched in the same instant they gave up: give them the game anyway rather than strand the other player.
            if (done != null) return Map.of("matched", true, "game", gamesApi.get(me, done));
        }
        return Map.of("matched", false);
    }

    /** How many people are looking right now, per game (shown as "3 people looking"). */
    @GetMapping("/stats")
    public Map<String, Object> stats(@Auth Long me) {
        Map<String, Object> out = new LinkedHashMap<>();
        long now = System.currentTimeMillis();
        synchronized (lock) {
            for (String k : KINDS) {
                LinkedHashMap<Long, Ticket> q = queues.get(k);
                out.put(k, q == null ? 0 : q.values().stream().filter(t -> now - t.at() <= STALE_MS && !t.userId().equals(me)).count());
            }
        }
        return out;
    }

    private boolean blocked(Long a, Long b) {
        return a.equals(b) || blocks.findByBlockerIdAndBlockedId(a, b).isPresent() || blocks.findByBlockerIdAndBlockedId(b, a).isPresent();
    }

    private static String write(Object o) {
        try {
            String s = GameController.JSON.writeValueAsString(o);
            if (s.length() > 2_000_000) throw ApiException.bad("TOO_BIG", "Game state too large.");
            return s;
        } catch (ApiException e) {
            throw e;
        } catch (Exception e) {
            throw ApiException.bad("JSON", "Couldn't read that game.");
        }
    }
}
