package np.groupexpenses.game;

import com.fasterxml.jackson.core.type.TypeReference;
import com.fasterxml.jackson.databind.ObjectMapper;
import lombok.RequiredArgsConstructor;
import np.groupexpenses.chat.ChatService;
import np.groupexpenses.chat.ChatSignals;
import np.groupexpenses.chat.Message;
import np.groupexpenses.chat.MessageRepository;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.common.Auth;
import np.groupexpenses.game.GameEntities.Game;
import np.groupexpenses.game.GameEntities.GameRepository;
import np.groupexpenses.group.GroupAccess;
import np.groupexpenses.push.PushService;
import np.groupexpenses.user.User;
import np.groupexpenses.user.UserLookup;
import np.groupexpenses.user.UserRepository;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.TransactionSynchronization;
import org.springframework.transaction.support.TransactionSynchronizationManager;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.context.request.async.DeferredResult;

import java.time.Instant;
import java.util.*;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.ConcurrentLinkedQueue;

/** Games in chats, points, leaderboards and rewards. */
@RestController
@RequestMapping("/api")
@RequiredArgsConstructor
public class GameController {
    static final Set<String> KINDS = Set.of("CHESS", "LUDO", "CALLBREAK", "MARRIAGE");
    static final Set<String> BOT_LEVELS = Set.of("easy", "medium", "hard");
    static final ObjectMapper JSON = new ObjectMapper();

    private final GameRepository games;
    private final GroupAccess access;
    private final MessageRepository messages;
    private final ChatService chat;
    private final ChatSignals chatSignals;
    private final UserLookup lookup;
    private final UserRepository users;
    private final PointsService points;
    private final PushService push;

    /** Phones waiting for the next move in a game (one server, so in memory). */
    private final Map<Long, Queue<DeferredResult<Map<String, Object>>>> waiters = new ConcurrentHashMap<>();

    record Create(String kind, Map<String, Object> config, List<Map<String, Object>> seats, Object state) {}
    record Move(Long version, Object state, Boolean done, List<Integer> winners, Long notifyUserId, String notifyText) {}
    record Claim(String game, String level, Integer stars, Integer seconds) {}
    record ItemIn(String id) {}

    // ------------------------------------------------------------------ games in a chat

    @PostMapping("/groups/{gid}/games")
    @Transactional
    public Map<String, Object> create(@Auth Long me, @PathVariable Long gid, @RequestBody Create in) {
        access.requireActive(gid, me);
        if (in.kind() == null || !KINDS.contains(in.kind())) throw ApiException.bad("KIND", "Pick Chess, Ludo, Callbreak or Marriage.");
        List<Map<String, Object>> seats = in.seats() == null ? List.of() : in.seats();
        int need = switch (in.kind()) { case "CHESS" -> 2; case "CALLBREAK" -> 4; default -> -1; };
        int most = "MARRIAGE".equals(in.kind()) ? 5 : 4;
        if (need > 0 ? seats.size() != need : seats.size() < 2 || seats.size() > most) throw ApiException.bad("SEATS", "Wrong number of players.");
        List<Map<String, Object>> clean = new ArrayList<>();
        Set<Long> seen = new HashSet<>();
        boolean mine = false;
        for (Map<String, Object> s : seats) {
            Map<String, Object> c = new LinkedHashMap<>();
            if (s.get("userId") instanceof Number n) {
                Long uid = n.longValue();
                if (!seen.add(uid) || !access.isActive(gid, uid)) throw ApiException.bad("SEATS", "Everyone playing must be in this chat.");
                c.put("userId", uid);
                if (uid.equals(me)) mine = true;
                else c.put("pending", true);
            } else if (s.get("bot") instanceof String b && BOT_LEVELS.contains(b)) {
                if ("CHESS".equals(in.kind())) throw ApiException.bad("SEATS", "Play the computer in chess from the Games screen.");
                c.put("bot", b);
            } else {
                c.put("open", true);
            }
            clean.add(c);
        }
        if (!mine) throw ApiException.bad("SEATS", "Take a seat in your own game.");
        Game g = new Game();
        g.setGroupId(gid);
        g.setKind(in.kind());
        g.setCreatedBy(me);
        g.setConfig(write(in.config() == null ? Map.of() : in.config()));
        g.setSeats(write(clean));
        g.setState(in.state() == null ? null : write(in.state()));
        g.setStatus(waiting(clean) ? Game.Status.OPEN : Game.Status.ACTIVE);
        g = games.save(g);
        User u = users.findById(me).orElseThrow();
        String name = switch (in.kind()) { case "CHESS" -> "♟️ Chess"; case "LUDO" -> "🎲 Ludo"; case "MARRIAGE" -> "💍 Marriage"; default -> "🃏 Callbreak"; };
        Message m = new Message();
        m.setGroupId(gid);
        m.setSenderId(me);
        m.setKind(Message.Kind.TEXT);
        m.setBody(u.firstName() + " started a game of " + name + ". Update Jhamgat to play.");
        m.setGameId(g.getId());
        m = messages.save(m);
        g.setMessageId(m.getId());
        chatSignals.changed(gid);
        chat.notifyMessage(m);
        return view(g, me);
    }

    @GetMapping("/games/{id}")
    public Map<String, Object> get(@Auth Long me, @PathVariable Long id) {
        return view(load(id, me), me);
    }

    /** Waits (up to 25 s) until the game moves past [since], then returns it. */
    @GetMapping("/games/{id}/wait")
    public DeferredResult<Map<String, Object>> await(@Auth Long me, @PathVariable Long id, @RequestParam long since) {
        Game g = load(id, me);
        DeferredResult<Map<String, Object>> r = new DeferredResult<>(25_000L, Map.of("version", since, "unchanged", true));
        if (g.getVersion() > since) {
            r.setResult(view(g, me));
            return r;
        }
        viewerOf.put(r, me);
        Queue<DeferredResult<Map<String, Object>>> q = waiters.computeIfAbsent(id, k -> new ConcurrentLinkedQueue<>());
        q.add(r);
        r.onCompletion(() -> {
            q.remove(r);
            viewerOf.remove(r);
        });
        // Re-check after queueing so a move landing in between isn't missed.
        Game again = games.findById(id).orElseThrow();
        if (again.getVersion() > since) r.setResult(view(again, me));
        return r;
    }

    /** Each waiter gets the game as they see it (their own seat). */
    private final Map<DeferredResult<Map<String, Object>>, Long> viewerOf = new ConcurrentHashMap<>();

    @PostMapping("/games/{id}/join")
    @Transactional
    public Map<String, Object> join(@Auth Long me, @PathVariable Long id) {
        Game g = load(id, me);
        if (g.getStatus() != Game.Status.OPEN) throw ApiException.conflict("STARTED", "This game has already started.");
        List<Map<String, Object>> seats = seats(g);
        for (Map<String, Object> s : seats) if (me.equals(num(s.get("userId")))) {
            s.remove("pending");
            return save(g, seats, me);
        }
        for (Map<String, Object> s : seats) if (Boolean.TRUE.equals(s.get("open"))) {
            s.remove("open");
            s.put("userId", me);
            return save(g, seats, me);
        }
        throw ApiException.conflict("FULL", "This game is full.");
    }

    /** The host starts now: free and unanswered seats go to the computer (Ludo and Callbreak). */
    @PostMapping("/games/{id}/start")
    @Transactional
    public Map<String, Object> start(@Auth Long me, @PathVariable Long id) {
        Game g = load(id, me);
        if (!g.getCreatedBy().equals(me)) throw ApiException.forbidden("Only the person who started the game can do that.");
        if (g.getStatus() != Game.Status.OPEN) return view(g, me);
        if ("CHESS".equals(g.getKind())) throw ApiException.bad("CHESS", "Chess needs your friend to join.");
        String level = String.valueOf(cfg(g).getOrDefault("level", "medium"));
        if (!BOT_LEVELS.contains(level)) level = "medium";
        List<Map<String, Object>> seats = seats(g);
        for (Map<String, Object> s : seats) if (Boolean.TRUE.equals(s.get("open")) || Boolean.TRUE.equals(s.get("pending"))) {
            s.clear();
            s.put("bot", level);
        }
        return save(g, seats, me);
    }

    @PostMapping("/games/{id}/cancel")
    @Transactional
    public Map<String, Object> cancel(@Auth Long me, @PathVariable Long id) {
        Game g = load(id, me);
        if (g.getStatus() == Game.Status.OPEN && (g.getCreatedBy().equals(me) || seatOf(g, me) >= 0)) {
            g.setStatus(Game.Status.CANCELLED);
            g.setFinishedAt(Instant.now());
            return save(g, seats(g), me);
        }
        throw ApiException.conflict("STARTED", "A started game ends when someone wins or resigns.");
    }

    /** A move: the new state, only if nobody moved since [version]. The last move can finish the game with winners. */
    @PostMapping("/games/{id}/move")
    @Transactional
    public Map<String, Object> move(@Auth Long me, @PathVariable Long id, @RequestBody Move in) {
        Game g = load(id, me);
        int seat = seatOf(g, me);
        if (seat < 0) throw ApiException.forbidden("You're watching this game.");
        if (g.getStatus() != Game.Status.ACTIVE)
            throw ApiException.conflict("OVER", "This game has finished.");
        if (in.version() == null || in.version() != g.getVersion())
            throw ApiException.conflict("MOVED", "Someone moved first.", Map.of("version", g.getVersion()));
        g.setState(write(in.state()));
        if (Boolean.TRUE.equals(in.done())) {
            g.setStatus(Game.Status.DONE);
            g.setFinishedAt(Instant.now());
            List<Integer> w = in.winners() == null ? List.of() : in.winners().stream().filter(x -> x != null && x >= 0 && x < seats(g).size()).distinct().toList();
            g.setWinners(String.join(",", w.stream().map(String::valueOf).toList()));
            List<Map<String, Object>> seats = seats(g);
            List<Long> humans = new ArrayList<>();
            Set<Long> winners = new HashSet<>();
            List<String> names = new ArrayList<>();
            for (int i = 0; i < seats.size(); i++) {
                Long uid = num(seats.get(i).get("userId"));
                if (uid != null) humans.add(uid);
                if (w.contains(i)) {
                    if (uid != null) winners.add(uid);
                    names.add(uid != null ? lookup.get(uid).firstName() : "The computer");
                }
            }
            points.gameFinished(g.getId(), g.getKind(), humans, winners);
            String game = switch (g.getKind()) { case "CHESS" -> "Chess"; case "LUDO" -> "Ludo"; case "MARRIAGE" -> "Marriage"; default -> "Callbreak"; };
            if (g.getGroupId() != null) chat.system(g.getGroupId(), null, names.isEmpty() ? game + " ended in a draw 🤝" : String.join(" & ", names) + " won " + game + " 🏆",
                    winners.size() == 1 ? winners.iterator().next() : null);
        }
        if (in.notifyUserId() != null && !in.notifyUserId().equals(me) && g.getGroupId() != null && g.getMessageId() != null && seats(g).stream().anyMatch(s -> in.notifyUserId().equals(num(s.get("userId"))))) {
            var group = access.group(g.getGroupId());
            String text = in.notifyText() == null || in.notifyText().isBlank() ? "Your move" : in.notifyText().substring(0, Math.min(80, in.notifyText().length()));
            push.onChatMessage(in.notifyUserId(), g.getGroupId(), group.isDirect() ? lookup.get(me).getName() : group.getName(), me, lookup.get(me).firstName(), g.getMessageId(), text);
        }
        return save(g, seats(g), me);
    }

    @GetMapping("/groups/{gid}/games")
    public List<Map<String, Object>> recent(@Auth Long me, @PathVariable Long gid) {
        access.requireActive(gid, me);
        return games.findTop20ByGroupIdOrderByIdDesc(gid).stream().map(g -> card(g, me)).toList();
    }

    // ------------------------------------------------------------------ points, quests, rewards, leaderboards

    @GetMapping("/games/me")
    public Map<String, Object> me(@Auth Long me) {
        User u = users.findById(me).orElseThrow();
        points.settleDaily(u);
        return points.me(u);
    }

    @PostMapping("/games/me/ai-win")
    public Map<String, Object> aiWin(@Auth Long me, @RequestBody Claim in) {
        User u = users.findById(me).orElseThrow();
        if (in.game() == null || !KINDS.contains(in.game())) throw ApiException.bad("KIND", "Unknown game.");
        points.aiWin(u, in.game(), in.level());
        points.settleDaily(u);
        return points.me(u);
    }

    @PostMapping("/games/me/level")
    public Map<String, Object> level(@Auth Long me, @RequestBody Map<String, Integer> in) {
        User u = users.findById(me).orElseThrow();
        Map<String, Object> r = new LinkedHashMap<>(points.level(u, in.getOrDefault("level", 0), in.getOrDefault("stars", 1)));
        r.put("me", points.me(u));
        return r;
    }

    /** Spends 100 points on a Teer rescue (three more hearts). */
    @PostMapping("/games/me/rescue")
    public Map<String, Object> rescue(@Auth Long me) {
        User u = users.findById(me).orElseThrow();
        points.spend(u, 100, "RESCUE", null);
        return points.me(u);
    }

    @PostMapping("/games/me/unlock")
    public Map<String, Object> unlock(@Auth Long me, @RequestBody ItemIn in) {
        User u = users.findById(me).orElseThrow();
        points.unlock(u, in.id());
        return points.me(u);
    }

    @PostMapping("/games/me/equip")
    public Map<String, Object> equip(@Auth Long me, @RequestBody ItemIn in) {
        User u = users.findById(me).orElseThrow();
        points.equip(u, in.id());
        return points.me(u);
    }

    @GetMapping("/games/leaderboard")
    public Map<String, Object> leaderboard(@Auth Long me, @RequestParam(defaultValue = "friends") String scope,
                                           @RequestParam(required = false) Long groupId, @RequestParam(defaultValue = "week") String period) {
        return points.leaderboard(me, scope, groupId, period);
    }

    // ------------------------------------------------------------------ helpers

    /** The small card shown in the chat for a game message. */
    public Map<String, Object> card(Game g, Long viewer) {
        Map<String, Object> v = new LinkedHashMap<>();
        v.put("id", g.getId());
        v.put("kind", g.getKind());
        v.put("status", g.getStatus());
        v.put("seats", seatViews(g));
        v.put("winners", winners(g));
        v.put("mySeat", seatOf(g, viewer));
        v.put("createdBy", g.getCreatedBy());
        v.put("config", read(g.getConfig()));
        return v;
    }

    Map<String, Object> view(Game g, Long viewer) {
        Map<String, Object> v = card(g, viewer);
        v.put("groupId", g.getGroupId());
        v.put("state", g.getState() == null ? null : read(g.getState()));
        v.put("version", g.getVersion());
        v.put("serverNow", Instant.now().toEpochMilli());
        v.put("publicMatch", g.isPublicMatch());
        Deque<Map<String, Object>> t = talk.get(g.getId());
        v.put("talk", t == null ? List.of() : List.copyOf(t));
        return v;
    }

    // ------------------------------------------------------------------ chat and reactions during a game

    /** What strangers in a quick match can say (no free text between people who don't know each other). */
    static final List<String> PHRASES = List.of("Hi 👋", "Good luck!", "Nice move!", "Oops 😅", "Well played 👏", "Thinking… 🤔",
            "Your turn!", "Hurry up 😄", "So close!", "GG 🤝", "Rematch?", "Bye 👋");
    static final Set<String> REACTIONS = Set.of("😂", "😮", "😎", "🔥", "👏", "😡", "😢", "❤️", "🎉", "🤝", "😱", "🙏");

    /** The last few lines said in each game (in memory: game talk is of the moment, like a table conversation). */
    private final Map<Long, Deque<Map<String, Object>>> talk = new ConcurrentHashMap<>();
    private final Map<Long, Long> lastSaid = new ConcurrentHashMap<>();
    private final java.util.concurrent.atomic.AtomicLong talkIds = new java.util.concurrent.atomic.AtomicLong(System.currentTimeMillis());

    record Say(String text, String emoji) {}

    @PostMapping("/games/{id}/say")
    public Map<String, Object> say(@Auth Long me, @PathVariable Long id, @RequestBody Say in) {
        Game g = load(id, me);
        int seat = seatOf(g, me);
        if (seat < 0) throw ApiException.forbidden("Only players can talk in a game.");
        String text = in.text() == null ? null : in.text().strip();
        String emoji = in.emoji() == null ? null : in.emoji().strip();
        if (emoji != null && !REACTIONS.contains(emoji)) throw ApiException.bad("EMOJI", "Pick one of the reactions.");
        if (text != null) {
            if (text.isEmpty()) text = null;
            else if (g.isPublicMatch() && !PHRASES.contains(text)) throw ApiException.bad("PHRASE", "In quick matches, pick one of the phrases.");
            else if (text.length() > 120) text = text.substring(0, 120);
        }
        if (text == null && emoji == null) throw ApiException.bad("EMPTY", "Say something.");
        long now = System.currentTimeMillis();
        Long prev = lastSaid.get(me);
        if (prev != null && now - prev < 700) throw new ApiException(org.springframework.http.HttpStatus.TOO_MANY_REQUESTS, "SLOW_DOWN", "Easy there!");
        lastSaid.put(me, now);
        Map<String, Object> line = new LinkedHashMap<>();
        line.put("id", talkIds.incrementAndGet());
        line.put("seat", seat);
        if (text != null) line.put("text", text);
        if (emoji != null) line.put("emoji", emoji);
        line.put("at", now);
        Deque<Map<String, Object>> t = talk.computeIfAbsent(id, k -> new java.util.concurrent.ConcurrentLinkedDeque<>());
        t.addLast(line);
        while (t.size() > 40) t.pollFirst();
        if (talk.size() > 5000) talk.keySet().removeIf(k -> k < id - 100_000);
        if (lastSaid.size() > 20000) lastSaid.clear();
        wake(id);
        return view(g, me);
    }

    private List<Map<String, Object>> seatViews(Game g) {
        List<Map<String, Object>> out = new ArrayList<>();
        List<Map<String, Object>> seats = seats(g);
        for (int i = 0; i < seats.size(); i++) {
            Map<String, Object> s = new LinkedHashMap<>(seats.get(i));
            s.put("seat", i);
            Long uid = num(s.get("userId"));
            if (uid != null) s.put("user", lookup.summary(uid));
            out.add(s);
        }
        return out;
    }

    private List<Integer> winners(Game g) {
        if (g.getWinners() == null || g.getWinners().isBlank()) return List.of();
        return Arrays.stream(g.getWinners().split(",")).map(Integer::valueOf).toList();
    }

    Map<String, Object> save(Game g, List<Map<String, Object>> seats, Long me) {
        g.setSeats(write(seats));
        if (g.getStatus() == Game.Status.OPEN && !waiting(seats)) g.setStatus(Game.Status.ACTIVE);
        g.setVersion(g.getVersion() + 1);
        g.setUpdatedAt(Instant.now());
        Game saved = games.save(g);
        Long gid = saved.getGroupId();
        Long id = saved.getId();
        // The chat card changes too (who joined, who won).
        if (gid != null) chatSignals.changed(gid);
        Runnable wake = () -> wake(id);
        if (TransactionSynchronizationManager.isSynchronizationActive()) {
            TransactionSynchronizationManager.registerSynchronization(new TransactionSynchronization() {
                @Override
                public void afterCommit() {
                    wake.run();
                }
            });
        } else wake.run();
        return view(saved, me);
    }

    private void wake(Long id) {
        Queue<DeferredResult<Map<String, Object>>> q = waiters.get(id);
        if (q == null) return;
        Game g = games.findById(id).orElse(null);
        if (g == null) return;
        DeferredResult<Map<String, Object>> r;
        while ((r = q.poll()) != null) {
            Long viewer = viewerOf.get(r);
            r.setResult(view(g, viewer == null ? -1L : viewer));
        }
    }

    Game load(Long id, Long me) {
        Game g = games.findById(id).orElseThrow(() -> ApiException.notFound("Game"));
        if (g.getGroupId() == null) {
            if (seatOf(g, me) < 0) throw ApiException.notFound("Game");
        } else access.requireActive(g.getGroupId(), me);
        return g;
    }

    private static boolean waiting(List<Map<String, Object>> seats) {
        return seats.stream().anyMatch(s -> Boolean.TRUE.equals(s.get("open")) || Boolean.TRUE.equals(s.get("pending")));
    }

    int seatOf(Game g, Long me) {
        List<Map<String, Object>> seats = seats(g);
        for (int i = 0; i < seats.size(); i++) if (me.equals(num(seats.get(i).get("userId"))) && !Boolean.TRUE.equals(seats.get(i).get("pending"))) return i;
        return -1;
    }

    private static Long num(Object o) {
        return o instanceof Number n ? n.longValue() : null;
    }

    private List<Map<String, Object>> seats(Game g) {
        try {
            return g.getSeats() == null ? new ArrayList<>() : JSON.readValue(g.getSeats(), new TypeReference<List<Map<String, Object>>>() {});
        } catch (Exception e) {
            throw new IllegalStateException(e);
        }
    }

    private Map<String, Object> cfg(Game g) {
        Object o = read(g.getConfig());
        return o instanceof Map<?, ?> m ? (Map<String, Object>) m : Map.of();
    }

    private static Object read(String s) {
        try {
            return s == null ? null : JSON.readValue(s, Object.class);
        } catch (Exception e) {
            return null;
        }
    }

    private static String write(Object o) {
        try {
            String s = JSON.writeValueAsString(o);
            if (s.length() > 2_000_000) throw ApiException.bad("TOO_BIG", "Game state too large.");
            return s;
        } catch (ApiException e) {
            throw e;
        } catch (Exception e) {
            throw ApiException.bad("JSON", "Couldn't read that game.");
        }
    }
}
