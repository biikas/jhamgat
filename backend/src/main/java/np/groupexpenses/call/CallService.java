package np.groupexpenses.call;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import np.groupexpenses.activity.ActivityService;
import np.groupexpenses.chat.ChatService;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.group.Group;
import np.groupexpenses.group.GroupAccess;
import np.groupexpenses.group.Membership;
import np.groupexpenses.group.MembershipRepository;
import np.groupexpenses.push.PushService;
import np.groupexpenses.support.SupportEntities;
import np.groupexpenses.user.UserLookup;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.data.domain.PageRequest;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import javax.crypto.Mac;
import javax.crypto.spec.SecretKeySpec;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.time.Instant;
import java.util.*;

/**
 * Voice calls between the two people in a direct chat. The server only passes each phone's session description
 * (offer/answer, with its network candidates) to the other, rings the callee by push, and logs the call in the chat.
 */
@Slf4j
@Service
@RequiredArgsConstructor
public class CallService {
    static final Duration RING = Duration.ofSeconds(45);
    /** A connected call nobody ended (both phones died) is closed after this. */
    static final Duration MAX_CALL = Duration.ofHours(4);
    static final List<String> LIVE = List.of(Call.RINGING, Call.ACCEPTED);

    private final CallRepository calls;
    private final GroupAccess access;
    private final MembershipRepository memberships;
    private final UserLookup users;
    private final PushService push;
    private final ChatService chat;
    private final ActivityService activity;
    private final SupportEntities.BlockRepository blocks;

    @Value("${app.calls.turn-urls:}") String turnUrls;
    @Value("${app.calls.turn-secret:}") String turnSecret;
    @Value("${app.calls.stun-urls:stun:stun.l.google.com:19302}") String stunUrls;
    @Value("${app.calls.cloudflare-key-id:}") String cfKeyId;
    @Value("${app.calls.cloudflare-token:}") String cfToken;

    private final ObjectMapper json = new ObjectMapper();
    private final HttpClient http = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(5)).build();

    /**
     * STUN and TURN servers for this person. TURN comes from our own coturn (credentials valid for a day, coturn's
     * REST-API scheme) and/or Cloudflare's hosted TURN. Without any TURN, phones behind carrier NAT can't hear each other.
     */
    public Map<String, Object> iceServers(Long userId) {
        List<Map<String, Object>> list = new ArrayList<>();
        if (!stunUrls.isBlank()) list.add(Map.of("urls", List.of(stunUrls.split("\\s*,\\s*"))));
        if (!turnUrls.isBlank() && !turnSecret.isBlank()) {
            String username = (Instant.now().getEpochSecond() + 86400) + ":" + userId;
            list.add(Map.of("urls", List.of(turnUrls.split("\\s*,\\s*")), "username", username, "credential", hmac(username)));
        }
        list.addAll(cloudflareTurn());
        return Map.of("iceServers", list);
    }

    /** Short-lived TURN credentials from Cloudflare Realtime (free tier); empty when not set up or unreachable. */
    List<Map<String, Object>> cloudflareTurn() {
        if (cfKeyId.isBlank() || cfToken.isBlank()) return List.of();
        try {
            HttpRequest req = HttpRequest.newBuilder(URI.create("https://rtc.live.cloudflare.com/v1/turn/keys/" + cfKeyId
                            + "/credentials/generate-ice-servers"))
                    .timeout(Duration.ofSeconds(5))
                    .header("Authorization", "Bearer " + cfToken)
                    .header("Content-Type", "application/json")
                    .POST(HttpRequest.BodyPublishers.ofString("{\"ttl\":86400}"))
                    .build();
            HttpResponse<String> res = http.send(req, HttpResponse.BodyHandlers.ofString());
            if (res.statusCode() / 100 != 2) {
                log.warn("Cloudflare TURN credentials failed: HTTP {}", res.statusCode());
                return List.of();
            }
            JsonNode servers = json.readTree(res.body()).path("iceServers");
            List<Map<String, Object>> out = new ArrayList<>();
            for (JsonNode s : servers.isArray() ? servers : List.of(servers)) {
                if (!s.hasNonNull("username")) continue; // their STUN entry: we already have one
                List<String> urls = new ArrayList<>();
                s.path("urls").forEach(u -> {
                    if (!u.asText().contains(":53?")) urls.add(u.asText()); // port 53 is blocked on many networks
                });
                if (!urls.isEmpty()) out.add(Map.of("urls", urls, "username", s.path("username").asText(), "credential", s.path("credential").asText()));
            }
            return out;
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            return List.of();
        } catch (Exception e) {
            log.warn("Cloudflare TURN credentials failed: {}", e.getMessage());
            return List.of();
        }
    }

    private String hmac(String username) {
        try {
            Mac mac = Mac.getInstance("HmacSHA1");
            mac.init(new SecretKeySpec(turnSecret.getBytes(StandardCharsets.UTF_8), "HmacSHA1"));
            return Base64.getEncoder().encodeToString(mac.doFinal(username.getBytes(StandardCharsets.UTF_8)));
        } catch (Exception e) {
            throw new IllegalStateException(e);
        }
    }

    @Transactional
    public Map<String, Object> start(Long userId, Long groupId, String offer) {
        access.requireActive(groupId, userId);
        Group g = access.group(groupId);
        if (!g.isDirect()) throw ApiException.bad("NOT_DIRECT", "Calls are one-to-one for now. Open a chat with one person to call them.");
        if (offer == null || offer.isBlank() || offer.length() > 60000) throw ApiException.bad("OFFER", "Couldn't start the call.");
        Long peer = memberships.findByGroupIdAndStatus(groupId, Membership.Status.ACTIVE).stream()
                .map(Membership::getUserId).filter(id -> !id.equals(userId)).findFirst()
                .orElseThrow(() -> ApiException.conflict("PEER_LEFT", "They're no longer in this chat."));
        if (blocks.findByBlockerIdAndBlockedId(peer, userId).isPresent() || blocks.findByBlockerIdAndBlockedId(userId, peer).isPresent()) {
            throw ApiException.forbidden("You can't call this person.");
        }
        expireStale();
        if (!liveFor(userId).isEmpty()) throw ApiException.conflict("IN_CALL", "You're already in a call.");
        String peerName = users.get(peer).firstName();
        if (!liveFor(peer).isEmpty()) {
            chat.system(groupId, null, "📵 " + peerName + " was on another call");
            throw ApiException.conflict("BUSY", peerName + " is on another call. Try again in a bit.");
        }
        Call c = new Call();
        c.setGroupId(groupId);
        c.setCallerId(userId);
        c.setCalleeId(peer);
        c.setOfferSdp(offer);
        c = calls.save(c);
        var caller = users.get(userId);
        Map<String, Object> data = new LinkedHashMap<>();
        data.put("kind", "call");
        data.put("callId", c.getId());
        data.put("groupId", groupId);
        data.put("callerId", userId);
        data.put("callerName", caller.getName());
        data.put("callerAvatar", caller.getAvatarFileId());
        push.onCallSignal(peer, data, (int) RING.toSeconds());
        return view(userId, c);
    }

    public Map<String, Object> get(Long userId, Long id) {
        Call c = mine(userId, id);
        if (expire(c)) c = calls.findById(id).orElseThrow();
        return view(userId, c);
    }

    /** The call ringing for me right now, if any (when the app opens from a call notification, or push is off). */
    public Map<String, Object> incoming(Long userId) {
        expireStale();
        return calls.findByCalleeIdAndStatusOrderByIdDesc(userId, Call.RINGING).stream().findFirst()
                .map(c -> view(userId, c)).orElse(Map.of());
    }

    @Transactional
    public Map<String, Object> answer(Long userId, Long id, String answer) {
        Call c = mine(userId, id);
        if (!userId.equals(c.getCalleeId())) throw ApiException.forbidden("Only the person being called can answer.");
        if (expire(c) || !Call.RINGING.equals(c.getStatus())) throw ApiException.conflict("CALL_OVER", "This call has ended.");
        if (answer == null || answer.isBlank() || answer.length() > 60000) throw ApiException.bad("ANSWER", "Couldn't answer the call.");
        c.setAnswerSdp(answer);
        c.setStatus(Call.ACCEPTED);
        c.setAnsweredAt(Instant.now());
        calls.save(c);
        // Other phones of mine stop ringing.
        push.onCallSignal(userId, Map.of("kind", "call_end", "callId", c.getId()), 60);
        return view(userId, c);
    }

    /** Hang up, decline or cancel: whatever fits the call's state. */
    @Transactional
    public Map<String, Object> end(Long userId, Long id) {
        Call c = mine(userId, id);
        if (expire(c) || !c.isLive()) return view(userId, c);
        Instant now = Instant.now();
        c.setEndedAt(now);
        if (Call.ACCEPTED.equals(c.getStatus())) {
            c.setStatus(Call.ENDED);
            chat.system(c.getGroupId(), null, "📞 Voice call · " + duration(Duration.between(c.getAnsweredAt(), now)));
        } else if (userId.equals(c.getCalleeId())) {
            c.setStatus(Call.DECLINED);
            chat.system(c.getGroupId(), null, "📵 " + users.get(c.getCalleeId()).firstName() + " declined a voice call");
        } else {
            c.setStatus(Call.CANCELLED);
            missed(c);
        }
        calls.save(c);
        Map<String, Object> stop = Map.of("kind", "call_end", "callId", c.getId());
        push.onCallSignal(c.other(userId), stop, 60);
        push.onCallSignal(userId, stop, 60);
        return view(userId, c);
    }

    /** Unanswered calls become missed; forgotten connected calls are closed. Runs every 15 s and on reads. */
    @Scheduled(fixedDelay = 15000)
    @Transactional
    public void expireStale() {
        for (Call c : calls.findByStatusIn(LIVE)) expire(c);
    }

    private boolean expire(Call c) {
        Instant now = Instant.now();
        if (Call.RINGING.equals(c.getStatus()) && c.getCreatedAt().plus(RING).isBefore(now)) {
            c.setStatus(Call.MISSED);
            c.setEndedAt(now);
            calls.save(c);
            missed(c);
            push.onCallSignal(c.getCalleeId(), Map.of("kind", "call_end", "callId", c.getId()), 60);
            return true;
        }
        if (Call.ACCEPTED.equals(c.getStatus()) && c.getAnsweredAt() != null && c.getAnsweredAt().plus(MAX_CALL).isBefore(now)) {
            c.setStatus(Call.ENDED);
            c.setEndedAt(now);
            calls.save(c);
            return true;
        }
        return false;
    }

    private void missed(Call c) {
        String caller = users.get(c.getCallerId()).firstName();
        chat.system(c.getGroupId(), null, "📵 Missed voice call from " + caller);
        activity.notify(c.getCalleeId(), "CALLS", "MISSED_CALL", "Missed call from " + caller, "Tap to call back.",
                c.getGroupId(), c.getCallerId(), "GROUP", c.getGroupId(), false);
    }

    private List<Call> liveFor(Long userId) {
        return calls.findByCallerIdAndStatusInOrCalleeIdAndStatusIn(userId, LIVE, userId, LIVE);
    }

    private Call mine(Long userId, Long id) {
        Call c = calls.findById(id).orElseThrow(() -> ApiException.notFound("Call"));
        if (!c.involves(userId)) throw ApiException.notFound("Call");
        return c;
    }

    static String duration(Duration d) {
        long s = Math.max(0, d.getSeconds());
        return s >= 3600 ? String.format("%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String.format("%d:%02d", s / 60, s % 60);
    }

    public List<Map<String, Object>> history(Long userId) {
        expireStale();
        List<Call> list = calls.history(userId, PageRequest.of(0, 200));
        Map<Long, Object> peers = new HashMap<>();
        List<Map<String, Object>> out = new ArrayList<>();
        for (Call c : list) {
            Long other = c.other(userId);
            Map<String, Object> v = new LinkedHashMap<>();
            v.put("id", c.getId());
            v.put("groupId", c.getGroupId());
            v.put("status", c.getStatus());
            v.put("outgoing", userId.equals(c.getCallerId()));
            // Missed for me: someone called and I never picked up.
            v.put("missed", userId.equals(c.getCalleeId()) && (Call.MISSED.equals(c.getStatus()) || Call.CANCELLED.equals(c.getStatus())));
            v.put("peer", peers.computeIfAbsent(other, users::summary));
            v.put("createdAt", c.getCreatedAt());
            v.put("answeredAt", c.getAnsweredAt());
            v.put("endedAt", c.getEndedAt());
            if (c.getAnsweredAt() != null && c.getEndedAt() != null) {
                v.put("durationSeconds", Math.max(0, Duration.between(c.getAnsweredAt(), c.getEndedAt()).getSeconds()));
            }
            out.add(v);
        }
        return out;
    }

    /** Removes one call (or, with no id, every call) from my call log only. Live calls stay. */
    @Transactional
    public Map<String, Object> hide(Long userId, Long id) {
        List<Call> list = id == null ? calls.history(userId, PageRequest.of(0, 10000)) : List.of(mine(userId, id));
        int n = 0;
        for (Call c : list) {
            if (c.isLive()) continue;
            if (userId.equals(c.getCallerId())) c.setCallerHidden(true);
            if (userId.equals(c.getCalleeId())) c.setCalleeHidden(true);
            n++;
        }
        calls.saveAll(list);
        return Map.of("cleared", n);
    }

    private Map<String, Object> view(Long userId, Call c) {
        Map<String, Object> v = new LinkedHashMap<>();
        v.put("id", c.getId());
        v.put("groupId", c.getGroupId());
        v.put("status", c.getStatus());
        v.put("outgoing", userId.equals(c.getCallerId()));
        v.put("peer", users.summary(c.other(userId)));
        v.put("createdAt", c.getCreatedAt());
        v.put("answeredAt", c.getAnsweredAt());
        // Each side only needs the other side's description.
        if (userId.equals(c.getCalleeId())) v.put("offer", c.getOfferSdp());
        if (userId.equals(c.getCallerId()) && c.getAnswerSdp() != null) v.put("answer", c.getAnswerSdp());
        return v;
    }
}
