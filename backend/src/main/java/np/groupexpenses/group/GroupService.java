package np.groupexpenses.group;

import np.groupexpenses.chat.ChatRead;
import lombok.RequiredArgsConstructor;
import np.groupexpenses.activity.ActivityService;
import np.groupexpenses.chat.ChatService;
import np.groupexpenses.chat.Message;
import np.groupexpenses.chat.MessageRepository;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.common.Hashing;
import np.groupexpenses.expense.Expense;
import np.groupexpenses.expense.ExpenseAccess;
import np.groupexpenses.outing.OutingRepository;
import np.groupexpenses.outing.Rsvp;
import np.groupexpenses.outing.RsvpRepository;
import np.groupexpenses.payment.Ledger;
import np.groupexpenses.payment.MoneyService;
import np.groupexpenses.user.User;
import np.groupexpenses.user.UserLookup;
import np.groupexpenses.user.UserSummary;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Duration;
import java.time.Instant;
import java.util.*;

@Service
@RequiredArgsConstructor
public class GroupService {
    static final Duration INVITE_TTL = Duration.ofDays(7);

    private final GroupRepository groups;
    private final MembershipRepository memberships;
    private final InviteRepository invites;
    private final GroupAccess access;
    private final ActivityService activity;
    private final ChatService chat;
    private final np.groupexpenses.user.Presence presence;
    private final MessageRepository messages;
    private final UserLookup users;
    private final MoneyService money;
    private final OutingRepository outings;
    private final RsvpRepository rsvps;
    private final ExpenseAccess expenseAccess;
    private final np.groupexpenses.chat.ChatRead.Repo chatReads;
    private final np.groupexpenses.chat.MessageHidden.Repo hiddenMessages;

    /** Shared chat themes; the app draws them, the server only names them for the chat notice. */
    static final Map<String, String> THEMES = Map.ofEntries(
            Map.entry("minimal", "Minimal ◻️"),
            Map.entry("ocean", "Ocean Blue 🫧"),
            Map.entry("blush", "Blush 🌷"),
            Map.entry("dashain", "Dashain 🪁"),
            Map.entry("tihar", "Tihar 🪔"),
            Map.entry("holi", "Holi 🎨"),
            Map.entry("teej", "Teej 💚"),
            Map.entry("chhath", "Chhath 🌅"),
            Map.entry("losar", "Losar 🐉"),
            Map.entry("nayabarsha", "Naya Barsha 🎉"),
            Map.entry("indrajatra", "Indra Jatra 🎭"),
            Map.entry("christmas", "Christmas 🎄"),
            Map.entry("himal", "Himalaya 🏔️"),
            Map.entry("laligurans", "Lali Gurans 🌺"),
            Map.entry("momo", "Momo & Chiya 🥟"),
            Map.entry("phewa", "Phewa Lake 🛶"),
            Map.entry("everest", "Everest Base 🧗"),
            Map.entry("chitwan", "Chitwan Safari 🦏"),
            Map.entry("thamel", "Thamel Nights 🎸"),
            Map.entry("dalbhat", "Dal Bhat Power 🍛"),
            Map.entry("swayambhu", "Swayambhu 🛕"),
            Map.entry("lumbini", "Lumbini Peace ☮️"),
            Map.entry("mustang", "Mustang Desert 🐎"),
            Map.entry("mayalu", "Mayalu 💕"),
            Map.entry("chill", "Chill Vibes 🌊"),
            Map.entry("night", "Night Sky 🌙"),
            Map.entry("galaxy", "Galaxy 🪐"),
            Map.entry("goldenhour", "Golden Hour 🌇"),
            Map.entry("zen", "Zen 🍃"),
            Map.entry("sunshine", "Sunshine 🌻"),
            Map.entry("aurora", "Aurora 🌈"),
            Map.entry("basanta", "Basanta 🌸"),
            Map.entry("monsoon", "Monsoon ☔"),
            Map.entry("sharad", "Sharad Sky ☁️"),
            Map.entry("jaado", "Jaado ❄️"),
            Map.entry("garmi", "Garmi 🍉"),
            Map.entry("party", "Party 🥳"),
            Map.entry("cricket", "Cricket 🏏"),
            Map.entry("football", "Football ⚽"),
            Map.entry("roadtrip", "Road Trip 🚙"),
            Map.entry("study", "Study Gang 📚"),
            Map.entry("paisa", "Paisa Mode 💸"),
            Map.entry("pets", "Kukur & Biralo 🐶"),
            Map.entry("gaming", "Gaming 🎮"),
            Map.entry("music", "Music 🎧"),
            Map.entry("foodie", "Foodie 🍕"),
            Map.entry("retro", "Retro Pop 📼"),
            // Moving scenes (0.1.41+): animated in the app; older apps show the classic look.
            Map.entry("live_himal", "Himalayan Dawn 🏔️"),
            Map.entry("live_diyo", "Diyo Night 🪔"),
            Map.entry("live_stars", "Starfall 🌠"),
            Map.entry("live_aurora", "Aurora 🌌"),
            Map.entry("live_monsoon", "Monsoon Window 🌧️"),
            Map.entry("live_gurans", "Lali Gurans 🌺"),
            Map.entry("live_holi", "Holi Colours 🎨"),
            Map.entry("live_snow", "Jaado Snow ❄️"),
            Map.entry("live_lake", "Phewa Sunset 🛶"),
            Map.entry("live_flags", "Prayer Flags 🎏"),
            Map.entry("live_kites", "Dashain Kites 🪁"),
            Map.entry("live_fireflies", "Jun-kiri 🌿"));

    /** memberIds: people picked from the creator's contacts, added straight in (like a WhatsApp group). */
    public record GroupInput(String name, String description, String groupType, Boolean requireApproval, List<Long> memberIds) {}

    // ------------------------------------------------------------------ groups

    public List<Map<String, Object>> list(Long userId) {
        List<Map<String, Object>> out = new ArrayList<>();
        Map<Long, Long> unread = unreadByGroup(userId);
        for (Membership m : memberships.findByUserId(userId)) {
            if (m.getStatus() == Membership.Status.DENIED || m.getStatus() == Membership.Status.REMOVED && !hasOutstanding(m.getGroupId(), userId)) continue;
            if (m.getStatus() == Membership.Status.LEFT && !hasOutstanding(m.getGroupId(), userId)) continue;
            Group g = access.group(m.getGroupId());
            if (g.isSpaceChannel()) continue;
            Map<String, Object> v = summary(g, m);
            if (m.isActive()) {
                Optional<ChatRead> read = chatReads.findByGroupIdAndUserId(g.getId(), userId);
                long cleared = read.map(ChatRead::getClearedUpTo).orElse(0L);
                // The newest message I still see (after my "Delete chat" point, not deleted for me).
                List<Message> recent = messages.findTop20ByGroupIdAndIdGreaterThanOrderByIdDesc(g.getId(), cleared);
                Set<Long> gone = new HashSet<>();
                if (!recent.isEmpty()) hiddenMessages.findByUserIdAndMessageIdIn(userId, recent.stream().map(Message::getId).toList())
                        .forEach(h -> gone.add(h.getMessageId()));
                Optional<Message> last = recent.stream().filter(x -> !gone.contains(x.getId())).findFirst();
                // A deleted one-to-one chat leaves the list until someone writes again.
                if (g.isDirect() && cleared > 0 && recent.isEmpty()) continue;
                v.putAll(money.totals(userId, money.load(List.of(g.getId()))));
                last.filter(x -> !x.getCreatedAt().isBefore(m.getJoinedAt()))
                        .ifPresent(msg -> v.put("lastMessage", preview(msg, userId, g.isDirect())));
                v.put("unreadCount", unread.getOrDefault(g.getId(), 0L));
            }
            out.add(v);
        }
        out.sort(Comparator.comparing((Map<String, Object> v) -> String.valueOf(v.getOrDefault("lastActivityAt", ""))).reversed());
        return out;
    }

    /**
     * Messages I haven't seen yet across my chats, for the number on the Chats tab. Muted and archived chats don't
     * count, the same way they don't buzz the phone.
     */
    public long unreadMessages(Long userId) {
        Map<Long, Long> unread = unreadByGroup(userId);
        if (unread.isEmpty()) return 0;
        long n = 0;
        for (Membership m : memberships.findByUserId(userId)) {
            Long c = unread.get(m.getGroupId());
            if (c == null || !m.isActive() || m.isMutedNow() || m.getArchivedByMeAt() != null) continue;
            Group g = access.group(m.getGroupId());
            if (g.getArchivedAt() != null || g.isSpaceChannel()) continue;
            n += c;
        }
        return n;
    }

    /** Unseen messages per chat (one query for all chats). */
    public Map<Long, Long> unreadByGroup(Long userId) {
        Map<Long, Long> out = new HashMap<>();
        for (Object[] row : messages.unreadByGroup(userId)) out.put(((Number) row[0]).longValue(), ((Number) row[1]).longValue());
        return out;
    }

    private Map<String, Object> summary(Group g, Membership m) {
        Map<String, Object> v = new LinkedHashMap<>();
        v.put("id", g.getId());
        v.put("name", g.getName());
        v.put("description", g.getDescription());
        v.put("groupType", g.getGroupType());
        v.put("currency", g.getCurrency());
        v.put("requireApproval", g.isRequireApproval());
        v.put("archived", g.getArchivedAt() != null);
        v.put("archivedByMe", m.getArchivedByMeAt() != null);
        v.put("memberCount", memberships.findByGroupIdAndStatus(g.getId(), Membership.Status.ACTIVE).size());
        v.put("myRole", m.getRole());
        v.put("myStatus", m.getStatus());
        v.put("muted", m.isMutedNow());
        v.put("mutedUntil", m.isMutedNow() ? m.getMutedUntil() : null);
        v.put("restricted", !m.isActive());
        v.put("lastActivityAt", messages.findFirstByGroupIdOrderByIdDesc(g.getId()).map(Message::getCreatedAt).orElse(g.getCreatedAt()));
        v.put("kind", g.getKind());
        v.put("theme", g.getTheme());
        if (g.isDirect()) {
            // A one-to-one chat is shown as the other person.
            memberships.findByGroupId(g.getId()).stream().filter(x -> !x.getUserId().equals(m.getUserId())).findFirst().ifPresent(o -> {
                UserSummary peer = users.summary(o.getUserId());
                v.put("peer", peer);
                v.put("peerPresence", presence.view(o.getUserId()));
                v.put("name", peer.name());
            });
        }
        return v;
    }

    /** The chat list line: "You: …" for my own messages; in a one-to-one chat their messages need no name. */
    private Map<String, Object> preview(Message msg, Long viewerId, boolean direct) {
        String who = msg.getSenderId() == null ? "" : viewerId.equals(msg.getSenderId()) ? "You: "
                : direct ? "" : users.get(msg.getSenderId()).firstName() + ": ";
        String text = msg.getDeletedAt() != null ? "Message deleted" : switch (msg.getKind()) {
            case PLAN -> "Plan · " + msg.getBody();
            case EXPENSE -> "Bill · " + msg.getBody();
            case IMAGE -> "Photo";
            case SYSTEM -> chat.systemText(msg, viewerId);
            default -> msg.getPollId() != null && msg.getBody() != null ? msg.getBody().lines().findFirst().orElse("📊 Poll") : msg.getBody();
        };
        Map<String, Object> out = new LinkedHashMap<>();
        out.put("text", who + text);
        out.put("at", msg.getCreatedAt());
        out.put("mine", viewerId.equals(msg.getSenderId()));
        if (viewerId.equals(msg.getSenderId()) && msg.getKind() != Message.Kind.SYSTEM && msg.getDeletedAt() == null) {
            out.put("tick", tick(msg, viewerId));
        }
        return out;
    }

    /**
     * The chat list's tick for my own last message, by the same rule as the ticks inside the chat:
     * SEEN once every other member (who was there when it was sent) has read it, DELIVERED once their apps have
     * been open since, otherwise SENT.
     */
    private String tick(Message msg, Long viewerId) {
        Map<Long, Long> lastRead = new HashMap<>();
        chatReads.findByGroupId(msg.getGroupId()).forEach(r -> lastRead.put(r.getUserId(), r.getLastReadId()));
        int total = 0, seen = 0, delivered = 0;
        for (Membership mem : memberships.findByGroupIdAndStatus(msg.getGroupId(), Membership.Status.ACTIVE)) {
            if (mem.getUserId().equals(viewerId)) continue;
            if (mem.getJoinedAt() != null && mem.getJoinedAt().isAfter(msg.getCreatedAt())) continue;
            total++;
            boolean s = lastRead.getOrDefault(mem.getUserId(), 0L) >= msg.getId();
            if (s) seen++;
            java.time.Instant at = presence.lastSeen(mem.getUserId());
            if (s || (at != null && !at.isBefore(msg.getCreatedAt()))) delivered++;
        }
        if (total == 0) return "SENT";
        return seen >= total ? "SEEN" : delivered >= total ? "DELIVERED" : "SENT";
    }

    @Transactional
    public Map<String, Object> create(Long userId, GroupInput in) {
        String name = validateName(in.name());
        Group g = new Group();
        g.setName(name);
        g.setDescription(blankToNull(in.description()));
        g.setGroupType(in.groupType() == null ? "FRIENDS" : in.groupType());
        g.setRequireApproval(Boolean.TRUE.equals(in.requireApproval()));
        g.setCreatedBy(userId);
        g = groups.save(g);
        Membership m = new Membership();
        m.setGroupId(g.getId());
        m.setUserId(userId);
        m.setRole(Membership.Role.OWNER);
        m.setJoinedAt(Instant.now().minusSeconds(1));
        memberships.save(m);
        newInvite(g, userId, null);
        String creator = users.get(userId).firstName();
        chat.system(g.getId(), null, creator + " created " + name, userId);
        if (in.memberIds() != null) addPeople(g, userId, in.memberIds());
        return detail(userId, g.getId());
    }

    /** Opens (or creates) the one-to-one chat between two people, like tapping a contact in WhatsApp. */
    @Transactional
    public Map<String, Object> direct(Long userId, Long otherId) {
        if (otherId == null || otherId.equals(userId)) throw ApiException.bad("INVALID_PERSON", "Pick someone else to chat with.");
        User other = users.get(otherId);
        if (other.getDeletedAt() != null || other.getSuspendedAt() != null) throw ApiException.notFound("Person");
        if (other.isOfficial()) throw ApiException.bad("OFFICIAL", "The Jhamgat account only posts news. For help, use Profile → Help & support.");
        String key = Math.min(userId, otherId) + ":" + Math.max(userId, otherId);
        Group g = groups.findByDirectKey(key).orElse(null);
        if (g == null) {
            g = new Group();
            g.setName("Direct chat");
            g.setKind("DIRECT");
            g.setDirectKey(key);
            g.setCreatedBy(userId);
            g = groups.save(g);
            for (Long id : List.of(userId, otherId)) {
                Membership mm = new Membership();
                mm.setGroupId(g.getId());
                mm.setUserId(id);
                mm.setRole(id.equals(userId) ? Membership.Role.OWNER : Membership.Role.ADMIN);
                mm.setInvitedBy(userId);
                mm.setJoinedAt(Instant.now().minusSeconds(1));
                memberships.save(mm);
            }
        } else {
            // Either person may have left the chat earlier: opening it again brings them back.
            for (Long id : List.of(userId, otherId)) {
                Membership mm = memberships.findByGroupIdAndUserId(g.getId(), id).orElseThrow();
                if (!mm.isActive()) {
                    mm.setStatus(Membership.Status.ACTIVE);
                    mm.setLeftAt(null);
                    memberships.save(mm);
                }
            }
            if (g.getArchivedAt() != null) {
                g.setArchivedAt(null);
                groups.save(g);
            }
        }
        return detail(userId, g.getId());
    }

    /**
     * Adds people straight into a group, like WhatsApp: picked from contacts or found by mobile number.
     * Any member can add people unless join approval is on; then only admins can.
     */
    @Transactional
    public Map<String, Object> addMembers(Long userId, Long groupId, List<Long> ids) {
        Membership me = access.requireActive(groupId, userId);
        Group g = access.group(groupId);
        if (g.isDirect()) throw ApiException.bad("DIRECT_CHAT", "This is a one-to-one chat. Start a group to bring in more people.");
        if (g.getArchivedAt() != null) throw ApiException.conflict("ARCHIVED", "This group is archived. Reopen it to add people.");
        if (g.isRequireApproval() && !me.canManage()) throw ApiException.forbidden("Only admins can add people to this group.");
        if (ids == null || ids.isEmpty()) throw ApiException.bad("NOBODY", "Pick at least one person.");
        if (addPeople(g, userId, ids).isEmpty()) throw ApiException.conflict("ALREADY_MEMBERS", "They're already in the group.");
        return detail(userId, groupId);
    }

    private List<String> addPeople(Group g, Long userId, List<Long> ids) {
        if (ids.size() > 100) throw ApiException.bad("TOO_MANY_MEMBERS", "Add up to 100 people at a time.");
        String adder = users.get(userId).firstName();
        List<String> added = new ArrayList<>();
        for (Long id : new LinkedHashSet<>(ids)) {
            if (id == null || id.equals(userId)) continue;
            User u = users.get(id);
            if (u.getDeletedAt() != null || u.getSuspendedAt() != null) continue;
            Membership mm = memberships.findByGroupIdAndUserId(g.getId(), id).orElse(null);
            if (mm != null && mm.isActive()) continue;
            if (mm == null) {
                mm = new Membership();
                mm.setGroupId(g.getId());
                mm.setUserId(id);
            }
            // Someone who left or was removed comes back as a plain member; a pending request is simply let in.
            mm.setRole(Membership.Role.MEMBER);
            mm.setStatus(Membership.Status.ACTIVE);
            mm.setInvitedBy(userId);
            mm.setLeftAt(null);
            mm.setJoinedAt(Instant.now().minusSeconds(1));
            memberships.save(mm);
            added.add(u.firstName());
            activity.notify(id, "GROUP", "ADDED_TO_GROUP", adder + " added you to " + g.getName(), "Say hello, plan together and split bills.",
                    g.getId(), userId, "GROUP", g.getId(), false);
        }
        if (!added.isEmpty()) chat.system(g.getId(), null, adder + " added " + String.join(", ", added), userId);
        if (memberships.findByGroupIdAndStatus(g.getId(), Membership.Status.PENDING).isEmpty()) activity.resolve("GROUP", g.getId(), "JOIN_REQUEST");
        return added;
    }

    /** Group name and chat theme. Like WhatsApp, anyone in the chat can change them; everyone sees a notice. */
    @Transactional
    public Map<String, Object> appearance(Long userId, Long groupId, String name, String theme) {
        access.requireActive(groupId, userId);
        Group g = access.group(groupId);
        String who = users.get(userId).firstName();
        if (name != null && !g.isDirect()) {
            String n = validateName(name);
            if (!n.equals(g.getName())) {
                g.setName(n);
                chat.system(groupId, null, who + " changed the group name to \"" + n + "\"", userId);
            }
        }
        if (theme != null) {
            String t = theme.isBlank() || "classic".equals(theme) ? null : theme;
            if (t != null && !THEMES.containsKey(t)) throw ApiException.bad("THEME", "That theme isn't available.");
            if (!Objects.equals(t, g.getTheme())) {
                g.setTheme(t);
                chat.system(groupId, null, t == null ? who + " switched the chat back to the classic look" : who + " changed the chat theme to " + THEMES.get(t), userId);
            }
        }
        groups.save(g);
        return detail(userId, groupId);
    }

    public Map<String, Object> detail(Long userId, Long groupId) {
        Membership me = access.membership(groupId, userId).orElseThrow(() -> ApiException.notFound("Group"));
        if (!me.isActive()) {
            if (!hasOutstanding(groupId, userId)) throw ApiException.notFound("Group");
        }
        Group g = access.group(groupId);
        Map<String, Object> v = summary(g, me);
        List<Map<String, Object>> members = new ArrayList<>();
        List<Map<String, Object>> requests = new ArrayList<>();
        if (me.isActive()) {
            for (Membership m : memberships.findByGroupId(groupId)) {
                User u = users.get(m.getUserId());
                Map<String, Object> row = new LinkedHashMap<>();
                row.put("user", UserSummary.of(u));
                row.put("role", m.getRole());
                row.put("status", m.getStatus());
                row.put("joinedAt", m.getJoinedAt());
                if (!m.getUserId().equals(userId)) row.putAll(presence.view(m.getUserId()));
                row.put("isMe", m.getUserId().equals(userId));
                if (m.isActive()) members.add(row);
                else if (m.getStatus() == Membership.Status.PENDING && me.canManage()) requests.add(row);
            }
            members.sort(Comparator.comparing((Map<String, Object> r) -> ((Membership.Role) r.get("role")).ordinal())
                    .thenComparing(r -> ((UserSummary) r.get("user")).name()));
        }
        v.put("members", members);
        v.put("requests", requests);
        v.put("canManage", me.canManage());
        v.put("isOwner", me.getRole() == Membership.Role.OWNER && me.isActive());
        memberships.findByGroupIdAndStatus(groupId, Membership.Status.ACTIVE).stream()
                .filter(m -> m.getRole() == Membership.Role.OWNER).findFirst()
                .ifPresent(o -> v.put("owner", users.summary(o.getUserId())));
        if (me.isActive()) {
            // What I'd still owe or get back here: shown before leaving, so nobody leaves without knowing.
            Map<String, Object> t = money.totals(userId, money.load(List.of(groupId)));
            v.put("myMoney", Map.of("owe", t.get("owe"), "owed", t.get("owed")));
        }
        return v;
    }

    @Transactional
    public Map<String, Object> update(Long userId, Long groupId, GroupInput in) {
        access.requireManager(groupId, userId);
        Group g = access.group(groupId);
        if (in.name() != null) {
            String n = validateName(in.name());
            if (!n.equals(g.getName())) chat.system(groupId, null, users.get(userId).firstName() + " changed the group name to \"" + n + "\"", userId);
            g.setName(n);
        }
        if (in.description() != null) g.setDescription(blankToNull(in.description()));
        if (in.groupType() != null) g.setGroupType(in.groupType());
        if (in.requireApproval() != null) g.setRequireApproval(in.requireApproval());
        groups.save(g);
        return detail(userId, groupId);
    }

    /** Archive (or unarchive) a chat in my own list only. Nobody else sees a change. */
    @Transactional
    public void archiveForMe(Long userId, Long groupId, boolean archive) {
        Membership m = access.requireActive(groupId, userId);
        m.setArchivedByMeAt(archive ? Instant.now() : null);
        memberships.save(m);
    }

    @Transactional
    public void archive(Long userId, Long groupId, boolean archive) {
        access.requireOwner(groupId, userId);
        Group g = access.group(groupId);
        g.setArchivedAt(archive ? Instant.now() : null);
        groups.save(g);
        chat.system(groupId, null, users.get(userId).firstName() + (archive ? " archived the group. Bills and history stay available." : " reopened the group."), userId);
    }

    @Transactional
    public void mute(Long userId, Long groupId, boolean muted, Integer hours) {
        Membership m = access.requireActive(groupId, userId);
        m.setMuted(muted);
        // 8 hours, 1 week, or always (no hours); capped at a year.
        m.setMutedUntil(muted && hours != null && hours > 0 ? Instant.now().plus(java.time.Duration.ofHours(Math.min(hours, 24 * 366))) : null);
        memberships.save(m);
    }

    // ------------------------------------------------------------------ members

    @Transactional
    public void setRole(Long userId, Long groupId, Long targetId, String role) {
        access.requireOwner(groupId, userId);
        Membership t = access.requireActive(groupId, targetId);
        if (t.getRole() == Membership.Role.OWNER) throw ApiException.bad("ROLE_INVALID", "Use transfer ownership to change the owner.");
        Membership.Role r = Membership.Role.valueOf(role);
        if (r == Membership.Role.OWNER) throw ApiException.bad("ROLE_INVALID", "Use transfer ownership instead.");
        t.setRole(r);
        memberships.save(t);
        activity.notify(targetId, "GROUP", "ROLE_CHANGED", "You're now " + (r == Membership.Role.ADMIN ? "an admin" : "a member") + " of " + access.group(groupId).getName(),
                null, groupId, userId, "GROUP", groupId, false);
    }

    @Transactional
    public void transferOwnership(Long userId, Long groupId, Long targetId) {
        Membership me = access.requireOwner(groupId, userId);
        Membership t = access.requireActive(groupId, targetId);
        if (t.getUserId().equals(userId)) return;
        t.setRole(Membership.Role.OWNER);
        me.setRole(Membership.Role.ADMIN);
        memberships.save(t);
        memberships.save(me);
        chat.system(groupId, null, users.get(userId).firstName() + " made " + users.get(targetId).firstName() + " the group owner", userId);
        activity.notify(targetId, "GROUP", "OWNERSHIP", "You now own " + access.group(groupId).getName(), null, groupId, userId, "GROUP", groupId, false);
    }

    @Transactional
    public Map<String, Object> remove(Long userId, Long groupId, Long targetId) {
        Membership me = access.requireManager(groupId, userId);
        Membership t = access.requireActive(groupId, targetId);
        if (t.getRole() == Membership.Role.OWNER) throw ApiException.forbidden("The owner can't be removed.");
        if (t.getRole() == Membership.Role.ADMIN && me.getRole() != Membership.Role.OWNER) throw ApiException.forbidden("Only the owner can remove an admin.");
        t.setStatus(Membership.Status.REMOVED);
        t.setLeftAt(Instant.now());
        memberships.save(t);
        chat.system(groupId, null, users.get(targetId).firstName() + " was removed from the group");
        boolean outstanding = hasOutstanding(groupId, targetId);
        activity.notify(targetId, "GROUP", "REMOVED", "You were removed from " + access.group(groupId).getName(),
                outstanding ? "You can still see and pay your unpaid bills there." : "Your past records stay in your history.",
                groupId, userId, "GROUP", groupId, false);
        return Map.of("outstandingRecords", outstanding);
    }

    @Transactional
    public Map<String, Object> leave(Long userId, Long groupId, Long newOwnerId) {
        Membership me = access.requireActive(groupId, userId);
        int active = memberships.findByGroupIdAndStatus(groupId, Membership.Status.ACTIVE).size();
        if (me.getRole() == Membership.Role.OWNER && active > 1) {
            if (newOwnerId == null || newOwnerId.equals(userId)) {
                throw ApiException.conflict("OWNER_MUST_TRANSFER", "Choose who will own the group after you leave.");
            }
            // Hand over and leave in one step.
            transferOwnership(userId, groupId, newOwnerId);
            me = access.requireActive(groupId, userId);
        }
        me.setStatus(Membership.Status.LEFT);
        me.setLeftAt(Instant.now());
        memberships.save(me);
        if (active == 1) {
            Group g = access.group(groupId);
            g.setArchivedAt(Instant.now());
            groups.save(g);
        }
        chat.system(groupId, null, users.get(userId).firstName() + " left the group", userId);
        return Map.of("outstandingRecords", hasOutstanding(groupId, userId));
    }

    /** Restricted view after leaving: only bills where the person still owes, is owed, or has a pending report. */
    public Map<String, Object> outstandingRecords(Long userId, Long groupId) {
        access.membership(groupId, userId).orElseThrow(() -> ApiException.notFound("Group"));
        var s = money.load(List.of(groupId));
        List<Map<String, Object>> rows = new ArrayList<>();
        for (Expense e : s.expenses()) {
            if (!e.isLive()) continue;
            if (userId.equals(e.getPayerId())) {
                Ledger.PayerSummary ps = Ledger.payerSummary(e, s.sharesOf(e), s.claimsOf(e));
                if (ps.outstanding() > 0 || ps.refundsDue() > 0) rows.add(Map.of("id", e.getId(), "title", e.getTitle(), "role", "PAYER", "amount", ps.outstanding()));
            } else {
                Ledger.Position p = Ledger.position(e, s.sharesOf(e), s.claimsOf(e), userId);
                if (p.outstanding() > 0 || p.pending() > 0 || p.overpaid() > 0) {
                    rows.add(Map.of("id", e.getId(), "title", e.getTitle(), "role", "PARTICIPANT", "amount", p.outstanding(), "payer", users.summary(e.getPayerId())));
                }
            }
        }
        return Map.of("groupName", access.group(groupId).getName(), "records", rows);
    }

    public boolean hasOutstanding(Long groupId, Long userId) {
        var s = money.load(List.of(groupId));
        for (Expense e : s.expenses()) {
            if (!e.isLive()) continue;
            if (userId.equals(e.getPayerId())) {
                Ledger.PayerSummary ps = Ledger.payerSummary(e, s.sharesOf(e), s.claimsOf(e));
                if (ps.outstanding() > 0 || ps.refundsDue() > 0) return true;
            } else {
                Ledger.Position p = Ledger.position(e, s.sharesOf(e), s.claimsOf(e), userId);
                if (p.outstanding() > 0 || p.pending() > 0 || p.overpaid() > 0) return true;
            }
        }
        return false;
    }

    @Transactional
    public void decideRequest(Long userId, Long groupId, Long targetId, boolean approve) {
        access.requireManager(groupId, userId);
        Membership t = access.membership(groupId, targetId).filter(m -> m.getStatus() == Membership.Status.PENDING)
                .orElseThrow(() -> ApiException.notFound("Join request"));
        Group g = access.group(groupId);
        if (approve) {
            t.setStatus(Membership.Status.ACTIVE);
            t.setJoinedAt(Instant.now());
            chat.system(groupId, null, users.get(targetId).firstName() + " joined", targetId);
            activity.notify(targetId, "GROUP", "JOIN_APPROVED", "You're in " + g.getName(), "Say hello and see upcoming plans.", groupId, userId, "GROUP", groupId, false);
        } else {
            t.setStatus(Membership.Status.DENIED);
            activity.notify(targetId, "GROUP", "JOIN_DENIED", "Your request to join " + g.getName() + " wasn't approved",
                    "Ask the person who invited you if you think this is a mistake.", null, userId, "GROUP", groupId, false);
        }
        memberships.save(t);
        if (memberships.findByGroupIdAndStatus(groupId, Membership.Status.PENDING).isEmpty()) activity.resolve("GROUP", groupId, "JOIN_REQUEST");
    }

    // ------------------------------------------------------------------ invites

    public Map<String, Object> currentInvite(Long userId, Long groupId) {
        Membership me = access.requireActive(groupId, userId);
        Group g = access.group(groupId);
        if (g.isDirect()) throw ApiException.bad("DIRECT_CHAT", "This is a one-to-one chat. Start a group to bring in more people.");
        Invite inv = invites.findByGroupIdAndRevokedAtIsNullOrderByCreatedAtDesc(groupId).stream()
                .filter(i -> i.getOutingId() == null && i.getExpiresAt().isAfter(Instant.now())).findFirst().orElse(null);
        if (inv == null && me.canManage()) inv = newInvite(g, userId, null);
        return inviteView(g, inv, me.canManage());
    }

    @Transactional
    public Map<String, Object> regenerate(Long userId, Long groupId) {
        access.requireManager(groupId, userId);
        if (access.group(groupId).isDirect()) throw ApiException.bad("DIRECT_CHAT", "One-to-one chats don't have invite links.");
        revokeAll(groupId);
        return inviteView(access.group(groupId), newInvite(access.group(groupId), userId, null), true);
    }

    @Transactional
    public Map<String, Object> revoke(Long userId, Long groupId) {
        access.requireManager(groupId, userId);
        revokeAll(groupId);
        return inviteView(access.group(groupId), null, true);
    }

    private void revokeAll(Long groupId) {
        for (Invite i : invites.findByGroupIdAndRevokedAtIsNullOrderByCreatedAtDesc(groupId)) {
            i.setRevokedAt(Instant.now());
            invites.save(i);
        }
    }

    Invite newInvite(Group g, Long userId, Long outingId) {
        String prefix = g.getName().replaceAll("[^A-Za-z]", "").toUpperCase();
        prefix = prefix.isEmpty() ? "GRP" : prefix.substring(0, Math.min(3, prefix.length()));
        String code;
        do { code = prefix + "-" + Hashing.randomCode(4); } while (invites.findByCode(code).isPresent());
        Invite i = new Invite();
        i.setGroupId(g.getId());
        i.setOutingId(outingId);
        i.setCode(code);
        i.setCreatedBy(userId);
        i.setExpiresAt(Instant.now().plus(INVITE_TTL));
        return invites.save(i);
    }

    private Map<String, Object> inviteView(Group g, Invite i, boolean canManage) {
        Map<String, Object> v = new LinkedHashMap<>();
        v.put("groupId", g.getId());
        v.put("groupName", g.getName());
        v.put("requireApproval", g.isRequireApproval());
        v.put("canManage", canManage);
        if (i != null) {
            v.put("code", i.getCode());
            v.put("link", "https://groupexpenses.app/join/" + i.getCode());
            v.put("appLink", "groupexpenses://join/" + i.getCode());
            v.put("expiresAt", i.getExpiresAt());
        }
        return v;
    }

    public static String normaliseCode(String raw) {
        if (raw == null) return "";
        String s = raw.trim();
        int slash = s.lastIndexOf('/');
        if (slash >= 0) s = s.substring(slash + 1);
        int q = s.indexOf('?');
        if (q >= 0) s = s.substring(0, q);
        s = s.toUpperCase().replaceAll("[^A-Z0-9]", "");
        if (s.length() > 3) s = s.substring(0, 3) + "-" + s.substring(3);
        return s;
    }

    /** Safe for unauthenticated visitors: no chat, debts, receipts or payment details. */
    public Map<String, Object> preview(String rawCode) {
        Invite i = invites.findByCode(normaliseCode(rawCode)).orElse(null);
        Map<String, Object> v = new LinkedHashMap<>();
        if (i == null) {
            v.put("status", "NOT_FOUND");
            return v;
        }
        Group g = access.group(i.getGroupId());
        v.put("code", i.getCode());
        v.put("groupName", g.getName());
        v.put("groupType", g.getGroupType());
        v.put("memberCount", memberships.findByGroupIdAndStatus(g.getId(), Membership.Status.ACTIVE).size());
        v.put("inviterFirstName", users.get(i.getCreatedBy()).firstName());
        v.put("requiresApproval", g.isRequireApproval());
        v.put("expiresAt", i.getExpiresAt());
        if (i.getOutingId() != null) outings.findById(i.getOutingId()).ifPresent(o -> v.put("outingTitle", o.getTitle()));
        v.put("status", g.getArchivedAt() != null ? "GROUP_UNAVAILABLE"
                : i.getRevokedAt() != null ? "REVOKED"
                : i.getExpiresAt().isBefore(Instant.now()) ? "EXPIRED" : "VALID");
        return v;
    }

    @Transactional
    public Map<String, Object> accept(Long userId, String rawCode) {
        Invite i = invites.findByCode(normaliseCode(rawCode))
                .orElseThrow(() -> ApiException.bad("INVITE_NOT_FOUND", "We couldn't find that invite. Check the code or ask for a new link."));
        Group g = access.group(i.getGroupId());
        Membership existing = memberships.findByGroupIdAndUserId(g.getId(), userId).orElse(null);
        Map<String, Object> r = new LinkedHashMap<>();
        r.put("groupId", g.getId());
        r.put("groupName", g.getName());
        r.put("outingId", i.getOutingId());
        if (existing != null && existing.isActive()) {
            r.put("result", "ALREADY_MEMBER");
            return r;
        }
        if (g.getArchivedAt() != null) throw new ApiException(HttpStatus.GONE, "GROUP_UNAVAILABLE", g.getName() + " is no longer active.");
        if (i.getRevokedAt() != null) throw new ApiException(HttpStatus.GONE, "INVITE_REVOKED", "This invite was turned off. Ask for a fresh link.");
        if (i.getExpiresAt().isBefore(Instant.now())) throw new ApiException(HttpStatus.GONE, "INVITE_EXPIRED", "This invite has expired. Ask for a fresh link.");
        if (existing != null && existing.getStatus() == Membership.Status.PENDING) {
            r.put("result", "PENDING");
            return r;
        }
        if (existing != null && existing.getStatus() == Membership.Status.DENIED) {
            throw ApiException.forbidden("Your request to join " + g.getName() + " wasn't approved. Ask the person who invited you.");
        }
        Membership m = existing == null ? new Membership() : existing;
        m.setGroupId(g.getId());
        m.setUserId(userId);
        m.setRole(Membership.Role.MEMBER);
        m.setInvitedBy(i.getCreatedBy());
        m.setRequestedAt(Instant.now());
        m.setLeftAt(null);
        String name = users.get(userId).firstName();
        // Someone who was removed can't simply walk back in with an old link: an admin must approve them.
        boolean wasRemoved = existing != null && existing.getStatus() == Membership.Status.REMOVED;
        if (g.isRequireApproval() || wasRemoved) {
            m.setStatus(Membership.Status.PENDING);
            memberships.save(m);
            for (Membership mgr : memberships.findByGroupIdAndStatus(g.getId(), Membership.Status.ACTIVE)) {
                if (mgr.canManage()) {
                    activity.notify(mgr.getUserId(), "GROUP", "JOIN_REQUEST", name + " wants to join " + g.getName(),
                            "Approve or decline in Members.", g.getId(), userId, "GROUP", g.getId(), true);
                }
            }
            r.put("result", "PENDING");
            return r;
        }
        m.setStatus(Membership.Status.ACTIVE);
        m.setJoinedAt(Instant.now());
        memberships.save(m);
        if (i.getOutingId() != null && rsvps.findByOutingIdAndUserId(i.getOutingId(), userId).isEmpty()) {
            Rsvp rs = new Rsvp();
            rs.setOutingId(i.getOutingId());
            rs.setUserId(userId);
            rsvps.save(rs);
        }
        chat.system(g.getId(), null, name + " joined", userId);
        activity.notify(i.getCreatedBy(), "GROUP", "MEMBER_JOINED", name + " joined " + g.getName(), null, g.getId(), userId, "GROUP", g.getId(), false);
        r.put("result", "JOINED");
        return r;
    }

    @Transactional
    public void requestFresh(Long userId, String rawCode) {
        Invite i = invites.findByCode(normaliseCode(rawCode)).orElseThrow(() -> ApiException.notFound("Invite"));
        activity.notify(i.getCreatedBy(), "GROUP", "FRESH_INVITE_REQUEST",
                users.get(userId).getName() + " asked for a new invite to " + access.group(i.getGroupId()).getName(),
                "Their link expired or was turned off. Share a fresh one from Invite.", i.getGroupId(), userId, "GROUP", i.getGroupId(), true);
    }

    private static String validateName(String name) {
        if (name == null || name.isBlank()) throw ApiException.bad("NAME_REQUIRED", "Give the group a name.");
        if (name.trim().length() > 60) throw ApiException.bad("NAME_TOO_LONG", "Keep the name under 60 characters.");
        return name.trim();
    }

    private static String blankToNull(String s) {
        return s == null || s.isBlank() ? null : s.trim();
    }
}
