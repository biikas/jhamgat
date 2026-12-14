package np.groupexpenses.official;

import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import np.groupexpenses.chat.ChatService;
import np.groupexpenses.chat.ChatSignals;
import np.groupexpenses.chat.Message;
import np.groupexpenses.chat.MessageRepository;
import np.groupexpenses.community.CommunityService;
import np.groupexpenses.group.Group;
import np.groupexpenses.group.GroupRepository;
import np.groupexpenses.group.Membership;
import np.groupexpenses.group.MembershipRepository;
import np.groupexpenses.user.User;
import np.groupexpenses.user.UserRepository;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;
import java.util.List;
import java.util.Optional;

/**
 * Everyone's one-to-one chat with the official Jhamgat account. The team writes in it from the admin portal
 * (text, photos, videos); people can reply and mute it, but not delete it or block the account.
 * It opens with a welcome message as soon as someone has a name on Jhamgat.
 */
@Slf4j
@Service
@RequiredArgsConstructor
public class OfficialThreads {
    private final CommunityService community;
    private final GroupRepository groups;
    private final MembershipRepository memberships;
    private final MessageRepository messages;
    private final UserRepository users;
    private final ChatSignals signals;
    private final ChatService chat;

    /** The first message in everyone's Jhamgat chat; off until its wording is approved (OFFICIAL_WELCOME=true). */
    @org.springframework.beans.factory.annotation.Value("${app.official.welcome:false}")
    private boolean sendWelcome;

    public Long officialId() { return community.officialAccount().getId(); }

    public boolean isOfficial(Long userId) {
        return userId != null && users.findById(userId).map(User::isOfficial).orElse(false);
    }

    /** Is this the official thread (a direct chat with the Jhamgat account)? */
    public boolean isOfficialThread(Group g) {
        if (g == null || !g.isDirect() || g.getDirectKey() == null) return false;
        String id = String.valueOf(officialId());
        String[] p = g.getDirectKey().split(":");
        return p.length == 2 && (p[0].equals(id) || p[1].equals(id));
    }

    public Optional<Group> find(Long userId) {
        Long o = officialId();
        return groups.findByDirectKey(Math.min(userId, o) + ":" + Math.max(userId, o));
    }

    /** Creates the thread (and its welcome message) if this person doesn't have one yet. Safe to call often. */
    @Transactional
    public Group ensure(Long userId) {
        User u = users.findById(userId).orElse(null);
        if (u == null || u.isOfficial() || u.getDeletedAt() != null || u.getDisplayName() == null) return null;
        Long o = officialId();
        String key = Math.min(userId, o) + ":" + Math.max(userId, o);
        Group g = groups.findByDirectKey(key).orElse(null);
        if (g != null) {
            // It can't be left: bring it back if an older app managed to.
            for (Membership m : memberships.findByGroupId(g.getId())) {
                if (!m.isActive()) {
                    m.setStatus(Membership.Status.ACTIVE);
                    m.setLeftAt(null);
                    memberships.save(m);
                }
            }
            return g;
        }
        g = new Group();
        g.setName("Jhamgat");
        g.setKind("DIRECT");
        g.setDirectKey(key);
        g.setCreatedBy(o);
        g = groups.save(g);
        for (Long id : List.of(userId, o)) {
            Membership m = new Membership();
            m.setGroupId(g.getId());
            m.setUserId(id);
            m.setRole(id.equals(o) ? Membership.Role.OWNER : Membership.Role.ADMIN);
            m.setInvitedBy(o);
            m.setJoinedAt(Instant.now().minusSeconds(2));
            memberships.save(m);
        }
        if (sendWelcome) post(g.getId(), welcome(u.firstName()), null, null, false);
        return g;
    }

    static String welcome(String name) {
        return "Namaste " + name + "! 🙏 Welcome to Jhamgat.\n\n"
                + "This is our official channel. We'll share news, tips and offers here. "
                + "If you need help, go to Profile, then Help and support.\n\n"
                + "To get started: find friends in Chats, plan an outing, split a bill, or ask Explore where to go tonight. "
                + "Have fun! 🎉";
    }

    /** A message from the Jhamgat account. [kind] is IMAGE, VIDEO or null for text. */
    @Transactional
    public Message post(Long groupId, String body, Long fileId, Message.Kind kind, boolean notify) {
        Message m = new Message();
        m.setGroupId(groupId);
        m.setSenderId(officialId());
        m.setKind(fileId == null ? Message.Kind.TEXT : kind);
        String text = body == null || body.isBlank() ? null : body.trim();
        if (text == null && kind == Message.Kind.VIDEO) text = "🎥 Video";
        m.setBody(text);
        m.setImageFileId(fileId);
        m = messages.save(m);
        signals.changed(groupId);
        if (notify) {
            try {
                chat.notifyMessage(m);
            } catch (RuntimeException e) {
                log.warn("Push for official message {} failed: {}", m.getId(), e.toString());
            }
        }
        return m;
    }
}
