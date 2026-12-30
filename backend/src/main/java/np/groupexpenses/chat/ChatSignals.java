package np.groupexpenses.chat;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.group.Membership;
import np.groupexpenses.group.MembershipRepository;
import np.groupexpenses.user.Presence;
import np.groupexpenses.user.UserLookup;
import org.springframework.stereotype.Component;
import org.springframework.transaction.support.TransactionSynchronization;
import org.springframework.transaction.support.TransactionSynchronizationManager;
import org.springframework.web.context.request.async.DeferredResult;

import java.time.Instant;
import java.util.*;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.ConcurrentLinkedQueue;
import java.util.concurrent.atomic.AtomicLong;

/**
 * Live chat without polling: an open chat asks "anything new since version N?" and the request waits (up to 25 s)
 * until something changes in that chat: a message, an edit, a reaction, a read receipt, or someone typing.
 * One server, so this lives in memory; after a restart versions start again and the app simply reloads.
 */
@Component
@RequiredArgsConstructor
public class ChatSignals {

    /** On undeploy, stop the scheduler thread, or every redeploy leaves an old copy of the app in memory. */
    @jakarta.annotation.PreDestroy
    void stop() {
        Timer.EXEC.shutdownNow();
    }

    public static final long WAIT_MS = 20_000;
    static final long TYPING_MS = 6_000;

    private final MessageRepository messages;
    private final MembershipRepository memberships;
    private final UserLookup users;
    private final Presence presence;

    private final Map<Long, AtomicLong> versions = new ConcurrentHashMap<>();
    private final Map<Long, Long> latestMessage = new ConcurrentHashMap<>();
    private final Map<Long, Map<Long, Long>> typing = new ConcurrentHashMap<>(); // group → user → until (ms)
    private final Map<Long, Queue<Waiter>> waiters = new ConcurrentHashMap<>();
    private final Map<String, Long> deliveredUpTo = new ConcurrentHashMap<>(); // "group:user" → message id

    record Waiter(Long userId, DeferredResult<Map<String, Object>> result) {}

    private AtomicLong version(Long gid) {
        // Start from the clock so an app that waited across a restart never mistakes old for new.
        return versions.computeIfAbsent(gid, k -> new AtomicLong(System.currentTimeMillis()));
    }

    /** Something changed in this chat: wake everyone waiting (after the database commit, so they can read it). */
    public void changed(Long gid) {
        Runnable r = () -> {
            latestMessage.remove(gid);
            version(gid).incrementAndGet();
            wake(gid);
        };
        if (TransactionSynchronizationManager.isSynchronizationActive()) {
            TransactionSynchronizationManager.registerSynchronization(new TransactionSynchronization() {
                @Override
                public void afterCommit() {
                    r.run();
                }
            });
        } else {
            r.run();
        }
    }

    /** Their app now has messages up to [messageId]: senders' ticks turn "delivered". */
    public void delivered(Long gid, Long userId, Long messageId) {
        if (messageId == null) return;
        Long before = deliveredUpTo.put(gid + ":" + userId, messageId);
        if (before == null || before < messageId) changed(gid);
        else deliveredUpTo.put(gid + ":" + userId, before);
    }

    public long deliveredUpTo(Long gid, Long userId) {
        return deliveredUpTo.getOrDefault(gid + ":" + userId, 0L);
    }

    public void cameOnline(Long userId) {
        for (Membership m : memberships.findByUserId(userId)) {
            if (m.isActive() && waiters.containsKey(m.getGroupId())) changed(m.getGroupId());
        }
    }

    public void typing(Long gid, Long userId, boolean on) {
        Map<Long, Long> t = typing.computeIfAbsent(gid, k -> new ConcurrentHashMap<>());
        boolean was = t.containsKey(userId) && t.get(userId) > System.currentTimeMillis();
        if (on) t.put(userId, System.currentTimeMillis() + TYPING_MS);
        else t.remove(userId);
        if (was != on) {
            version(gid).incrementAndGet();
            wake(gid);
        }
    }

    /** Answers now if something is newer than [since]; otherwise waits until something is, or 25 s pass. */
    public DeferredResult<Map<String, Object>> await(Long gid, Long userId, Long since) {
        DeferredResult<Map<String, Object>> r = new DeferredResult<>(WAIT_MS + 5_000);
        if (since == null || version(gid).get() != since) {
            r.setResult(snapshot(gid, userId));
            return r;
        }
        Waiter w = new Waiter(userId, r);
        Queue<Waiter> q = waiters.computeIfAbsent(gid, k -> new ConcurrentLinkedQueue<>());
        q.add(w);
        r.onCompletion(() -> q.remove(w));
        r.onTimeout(() -> r.setResult(snapshot(gid, userId)));
        // Safety: the servlet timeout may differ; answer a little before it either way.
        Timer.schedule(() -> {
            if (!r.isSetOrExpired()) r.setResult(snapshot(gid, userId));
        }, WAIT_MS);
        return r;
    }

    private void wake(Long gid) {
        Queue<Waiter> q = waiters.get(gid);
        if (q == null) return;
        for (Waiter w; (w = q.poll()) != null; ) {
            if (!w.result().isSetOrExpired()) w.result().setResult(snapshot(gid, w.userId()));
        }
    }

    Map<String, Object> snapshot(Long gid, Long userId) {
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("version", version(gid).get());
        m.put("latestMessageId", latestMessage.computeIfAbsent(gid,
                k -> messages.findFirstByGroupIdOrderByIdDesc(gid).map(Message::getId).orElse(0L)));
        long now = System.currentTimeMillis();
        List<Map<String, Object>> who = new ArrayList<>();
        typing.getOrDefault(gid, Map.of()).forEach((uid, until) -> {
            if (until > now && !uid.equals(userId)) who.add(Map.of("id", uid, "name", users.get(uid).firstName()));
        });
        m.put("typing", who);
        Map<String, Object> people = new LinkedHashMap<>();
        for (Membership mem : memberships.findByGroupIdAndStatus(gid, Membership.Status.ACTIVE)) {
            if (!mem.getUserId().equals(userId)) people.put(String.valueOf(mem.getUserId()), presence.view(mem.getUserId()));
        }
        m.put("presence", people);
        return m;
    }

    /** A tiny shared scheduler for the long-poll safety answers. */
    static final class Timer {
        private static final java.util.concurrent.ScheduledExecutorService EXEC =
                java.util.concurrent.Executors.newSingleThreadScheduledExecutor(r -> {
                    Thread t = new Thread(r, "chat-signals");
                    t.setDaemon(true);
                    return t;
                });

        static void schedule(Runnable r, long ms) {
            EXEC.schedule(r, ms, java.util.concurrent.TimeUnit.MILLISECONDS);
        }
    }
}
