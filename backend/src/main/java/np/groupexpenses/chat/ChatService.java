package np.groupexpenses.chat;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.activity.ActivityItem;
import np.groupexpenses.activity.ActivityRepository;
import np.groupexpenses.group.GroupAccess;
import np.groupexpenses.group.Membership;
import np.groupexpenses.group.MembershipRepository;
import np.groupexpenses.push.PushService;
import np.groupexpenses.user.UserLookup;
import org.springframework.stereotype.Service;

import java.time.Instant;

@Service
@RequiredArgsConstructor
public class ChatService {
    private final MessageRepository messages;
    private final MembershipRepository memberships;
    private final ActivityRepository activity;
    private final GroupAccess access;
    private final UserLookup users;
    private final PushService push;
    private final ChatSignals signals;

    public Message postCard(Long groupId, Long outingId, Long senderId, Message.Kind kind, Long refId, String body) {
        Message m = new Message();
        m.setGroupId(groupId);
        m.setOutingId(outingId);
        m.setSenderId(senderId);
        m.setKind(kind);
        m.setRefId(refId);
        m.setBody(body);
        m = messages.save(m);
        signals.changed(groupId);
        return m;
    }

    public Message system(Long groupId, Long outingId, String body) {
        return postCard(groupId, outingId, null, Message.Kind.SYSTEM, null, body);
    }

    /** A system line that starts with the actor's first name ("Bikash created Trip"); the actor reads "You created Trip". */
    public Message system(Long groupId, Long outingId, String body, Long actorId) {
        Message m = new Message();
        m.setGroupId(groupId);
        m.setOutingId(outingId);
        m.setKind(Message.Kind.SYSTEM);
        m.setBody(body);
        m.setActorId(actorId);
        m = messages.save(m);
        signals.changed(groupId);
        return m;
    }

    /** The system line as [viewerId] should read it. */
    public String systemText(Message m, Long viewerId) {
        String b = m.getBody();
        if (b == null || m.getActorId() == null || !m.getActorId().equals(viewerId)) return b;
        String first = users.get(m.getActorId()).firstName();
        return b.startsWith(first + " ") ? "You" + b.substring(first.length()) : b;
    }

    /**
     * Collapses chat notifications: one unread item per group per person ("Asha messaged you · Friday Friends"),
     * with a count of new messages instead of their text. Reading the chat clears it. Muted members get none unless they're @mentioned.
     */
    public void notifyMessage(Message m) {
        var group = access.group(m.getGroupId());
        String sender = m.getSenderId() == null ? "" : users.get(m.getSenderId()).firstName();
        // A one-to-one chat has no name of its own: it's titled with the sender, like WhatsApp.
        String groupName = group.isDirect() && m.getSenderId() != null ? users.get(m.getSenderId()).getName() : group.getName();
        String text = m.getKind() == Message.Kind.IMAGE ? "📷 Photo" : m.getKind() == Message.Kind.VIDEO ? "🎥 Video" : m.getKind() == Message.Kind.VOICE ? "🎤 Voice message"
                : m.getPollId() != null && m.getBody() != null ? m.getBody().lines().findFirst().orElse("📊 Poll") : m.getBody();
        var mentioned = m.mentions();
        // Spaces channels are read in Jhamgat Desktop (unread counts there); phones don't list them, so no buzz.
        if (group.isSpaceChannel()) return;
        for (Membership mem : memberships.findByGroupIdAndStatus(m.getGroupId(), Membership.Status.ACTIVE)) {
            boolean me = mentioned.contains(mem.getUserId());
            // A mention gets through even when the chat is muted or archived, like WhatsApp.
            boolean quiet = mem.isMutedNow() || mem.getArchivedByMeAt() != null;
            if (mem.getUserId().equals(m.getSenderId()) || quiet && !me) continue;
            push.onChatMessage(mem.getUserId(), m.getGroupId(), groupName, m.getSenderId(), sender, m.getId(), me ? "Mentioned you: " + text : text);
            ActivityItem existing = activity.findByUserIdAndGroupIdAndCategoryAndUnreadTrueOrderByCreatedAtDesc(mem.getUserId(), m.getGroupId(), "MESSAGES")
                    .stream().findFirst().orElse(null);
            String who = sender.isBlank() ? "Someone" : sender;
            String title = who + (me ? " mentioned you" : " messaged you");
            if (existing != null) {
                int n = existing.getEventCount() + 1;
                existing.setEventCount(n);
                // Keep "mentioned you" until the chat is read, even if more messages follow.
                if (me || !existing.getTitle().endsWith("mentioned you")) existing.setTitle(title);
                existing.setBody(n + " new messages · " + groupName);
                existing.setActorId(m.getSenderId());
                existing.setCreatedAt(Instant.now());
                activity.save(existing);
            } else {
                ActivityItem a = new ActivityItem();
                a.setUserId(mem.getUserId());
                a.setCategory("MESSAGES");
                a.setType("MESSAGE");
                a.setTitle(title);
                a.setBody(groupName);
                a.setGroupId(m.getGroupId());
                a.setActorId(m.getSenderId());
                a.setRefType("GROUP");
                a.setRefId(m.getGroupId());
                activity.save(a);
            }
        }
    }

}
