package np.groupexpenses.room;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.call.CallService;
import np.groupexpenses.chat.ChatService;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.group.Group;
import np.groupexpenses.group.GroupAccess;
import np.groupexpenses.group.Membership;
import np.groupexpenses.group.MembershipRepository;
import np.groupexpenses.user.UserLookup;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;

import java.security.SecureRandom;
import java.time.Duration;
import java.time.Instant;
import java.util.*;
import java.util.concurrent.ConcurrentHashMap;

/**
 * Live voice/video rooms: Spaces voice channels and group calls in chats. Media goes person to person (a mesh, so
 * up to 8 people) through the same STUN/TURN servers as calls; this only keeps who is in the room and passes the
 * connection descriptions between them. Kept in memory: a room lives only while people are in it.
 */
@Service
@RequiredArgsConstructor
public class RoomService {
    public static final int MAX = 8;
    private static final Duration STALE = Duration.ofSeconds(35);
    private static final long WAIT_MS = 20_000;
    private static final int MAX_SDP = 60_000;

    private final GroupAccess access;
    private final MembershipRepository memberships;
    private final UserLookup users;
    private final ChatService chat;
    private final CallService calls;
    private final SecureRandom random = new SecureRandom();
    private final Map<Long, Room> rooms = new ConcurrentHashMap<>();

    static final class Peer {
        final Long userId;
        final String sid;
        final long joinSeq;
        final Instant joinedAt = Instant.now();
        volatile Instant seen = Instant.now();
        boolean muted, video, screen, deafened;
        final List<Map<String, Object>> inbox = new ArrayList<>();

        Peer(Long userId, String sid, long joinSeq) { this.userId = userId; this.sid = sid; this.joinSeq = joinSeq; }
    }

    static final class Room {
        final Long groupId;
        final Instant startedAt = Instant.now();
        final Map<Long, Peer> peers = new LinkedHashMap<>();
        long version = 1, seq;

        Room(Long groupId) { this.groupId = groupId; }
    }

    private boolean roomKind(Group g) {
        return "VOICE".equals(g.getKind()) || "GROUP".equals(g.getKind());
    }

    private Group check(Long userId, Long groupId) {
        access.requireActive(groupId, userId);
        Group g = access.group(groupId);
        if (!roomKind(g) || g.getArchivedAt() != null) throw ApiException.bad("NO_ROOM", "Calls aren't available here.");
        return g;
    }

    public Map<String, Object> join(Long userId, Long groupId, boolean muted, boolean video) {
        Group g = check(userId, groupId);
        boolean started;
        Map<String, Object> out;
        synchronized (rooms) {
            Room r = rooms.computeIfAbsent(groupId, Room::new);
            synchronized (r) {
                reap(r);
                if (!r.peers.containsKey(userId) && r.peers.size() >= MAX) {
                    throw ApiException.conflict("ROOM_FULL", "This room is full (" + MAX + " people). Try again when someone leaves.");
                }
                started = r.peers.isEmpty();
                Peer old = r.peers.remove(userId); // joining again from another window replaces the old one
                Peer p = new Peer(userId, token(), ++r.seq);
                p.muted = muted;
                p.video = video;
                r.peers.put(userId, p);
                r.version++;
                r.notifyAll();
                out = view(r, p);
                out.put("sid", p.sid);
                out.put("replaced", old != null);
            }
        }
        out.putAll(calls.iceServers(userId));
        if (started && !"VOICE".equals(g.getKind())) {
            chat.system(groupId, null, "📞 " + users.get(userId).firstName() + " started a call", userId);
        }
        return out;
    }

    public Map<String, Object> leave(Long userId, Long groupId, String sid) {
        Room r = rooms.get(groupId);
        if (r == null) return Map.of("left", true);
        boolean ended = false;
        long minutes = 0;
        synchronized (r) {
            Peer p = r.peers.get(userId);
            if (p != null && p.sid.equals(sid)) {
                r.peers.remove(userId);
                r.version++;
                r.notifyAll();
            }
            if (r.peers.isEmpty()) {
                rooms.remove(groupId, r);
                ended = true;
                minutes = Duration.between(r.startedAt, Instant.now()).toMinutes();
            }
        }
        if (ended) endedNote(groupId, minutes);
        return Map.of("left", true);
    }

    private void endedNote(Long groupId, long minutes) {
        try {
            Group g = access.group(groupId);
            if (!"VOICE".equals(g.getKind())) chat.system(groupId, null, "📞 Call ended · " + (minutes < 1 ? "under a minute" : minutes + " min"));
        } catch (RuntimeException ignored) {
            // the chat is gone; nothing to note
        }
    }

    public Map<String, Object> state(Long userId, Long groupId, String sid, Boolean muted, Boolean video, Boolean screen, Boolean deafened) {
        Room r = room(groupId);
        synchronized (r) {
            Peer p = me(r, userId, sid);
            if (muted != null) p.muted = muted;
            if (video != null) p.video = video;
            if (screen != null) p.screen = screen;
            if (deafened != null) p.deafened = deafened;
            p.seen = Instant.now();
            r.version++;
            r.notifyAll();
            return view(r, p);
        }
    }

    /** Pass a connection description (offer or answer) to someone else in the room. */
    public Map<String, Object> signal(Long userId, Long groupId, String sid, Long to, String kind, String sdp) {
        if (!"offer".equals(kind) && !"answer".equals(kind)) throw ApiException.bad("SIGNAL", "Unknown signal.");
        if (sdp == null || sdp.isBlank() || sdp.length() > MAX_SDP) throw ApiException.bad("SIGNAL", "Couldn't connect.");
        Room r = room(groupId);
        synchronized (r) {
            Peer p = me(r, userId, sid);
            Peer target = r.peers.get(to);
            if (target == null) throw ApiException.conflict("GONE", "They left the room.");
            Map<String, Object> s = new LinkedHashMap<>();
            s.put("from", userId);
            s.put("fromSid", p.sid);
            s.put("kind", kind);
            s.put("sdp", sdp);
            target.inbox.add(s);
            if (target.inbox.size() > 50) target.inbox.remove(0);
            p.seen = Instant.now();
            r.notifyAll();
            return Map.of("sent", true);
        }
    }

    /** Waits (up to 20 s) for someone to join, leave, change state, or send this person a signal. */
    public Map<String, Object> poll(Long userId, Long groupId, String sid, long since) throws InterruptedException {
        access.requireActive(groupId, userId);
        Room r = rooms.get(groupId);
        if (r == null) return Map.of("gone", true);
        synchronized (r) {
            long end = System.currentTimeMillis() + WAIT_MS;
            while (true) {
                Peer p = r.peers.get(userId);
                if (p == null || !p.sid.equals(sid)) return Map.of("gone", true);
                p.seen = Instant.now();
                reap(r);
                if (r.version != since || !p.inbox.isEmpty()) {
                    Map<String, Object> v = view(r, p);
                    v.put("signals", new ArrayList<>(p.inbox));
                    p.inbox.clear();
                    return v;
                }
                long left = end - System.currentTimeMillis();
                if (left <= 0) {
                    Map<String, Object> v = view(r, p);
                    v.put("signals", List.of());
                    return v;
                }
                r.wait(Math.min(left, 5000));
            }
        }
    }

    /** Who is in a room right now (for channel lists and "join call" banners); empty when nobody is. */
    public List<Map<String, Object>> participants(Long groupId) {
        Room r = rooms.get(groupId);
        if (r == null) return List.of();
        synchronized (r) {
            reap(r);
            return roster(r);
        }
    }

    /** Calls going on in my chats (not voice channels), so the app can offer "Join". */
    public List<Map<String, Object>> active(Long userId) {
        List<Map<String, Object>> out = new ArrayList<>();
        for (Room r : rooms.values()) {
            if (!access.isActive(r.groupId, userId)) continue;
            Group g = access.group(r.groupId);
            if ("VOICE".equals(g.getKind())) continue;
            List<Map<String, Object>> people;
            synchronized (r) {
                reap(r);
                if (r.peers.isEmpty()) continue;
                people = roster(r);
            }
            out.add(Map.of("groupId", r.groupId, "startedAt", r.startedAt, "participants", people));
        }
        return out;
    }

    @Scheduled(fixedDelay = 15_000)
    public void cleanup() {
        for (Room r : rooms.values()) {
            boolean ended = false;
            long minutes = 0;
            synchronized (r) {
                reap(r);
                if (r.peers.isEmpty() && rooms.remove(r.groupId, r)) {
                    ended = true;
                    minutes = Duration.between(r.startedAt, Instant.now()).toMinutes();
                }
            }
            if (ended) endedNote(r.groupId, minutes);
        }
    }

    // ------------------------------------------------------------------ helpers

    private void reap(Room r) {
        Instant cutoff = Instant.now().minus(STALE);
        if (r.peers.values().removeIf(p -> p.seen.isBefore(cutoff) || !access.isActive(r.groupId, p.userId))) {
            r.version++;
            r.notifyAll();
        }
    }

    private Room room(Long groupId) {
        Room r = rooms.get(groupId);
        if (r == null) throw ApiException.conflict("GONE", "This call has ended.");
        return r;
    }

    private Peer me(Room r, Long userId, String sid) {
        Peer p = r.peers.get(userId);
        if (p == null || !p.sid.equals(sid)) throw ApiException.conflict("GONE", "You're no longer in this call.");
        return p;
    }

    private List<Map<String, Object>> roster(Room r) {
        var people = users.summaries(r.peers.keySet());
        List<Map<String, Object>> out = new ArrayList<>();
        for (Peer p : r.peers.values()) {
            Map<String, Object> v = new LinkedHashMap<>();
            v.put("user", people.get(p.userId));
            v.put("joinSeq", p.joinSeq);
            v.put("joinedAt", p.joinedAt);
            v.put("muted", p.muted);
            v.put("video", p.video);
            v.put("screen", p.screen);
            v.put("deafened", p.deafened);
            out.add(v);
        }
        return out;
    }

    private Map<String, Object> view(Room r, Peer me) {
        Map<String, Object> v = new LinkedHashMap<>();
        v.put("groupId", r.groupId);
        v.put("version", r.version);
        v.put("startedAt", r.startedAt);
        v.put("me", me.userId);
        v.put("myJoinSeq", me.joinSeq);
        v.put("participants", roster(r));
        return v;
    }

    private String token() {
        byte[] b = new byte[12];
        random.nextBytes(b);
        return Base64.getUrlEncoder().withoutPadding().encodeToString(b);
    }

    /** Used by spaces when someone leaves: drop them from any room in those groups. */
    public void kick(Long groupId, Long userId) {
        Room r = rooms.get(groupId);
        if (r == null) return;
        synchronized (r) {
            if (r.peers.remove(userId) != null) {
                r.version++;
                r.notifyAll();
            }
        }
    }

}
