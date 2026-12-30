package np.groupexpenses.space;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.chat.ChatService;
import np.groupexpenses.chat.Message;
import np.groupexpenses.chat.MessageRepository;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.group.*;
import np.groupexpenses.room.RoomService;
import np.groupexpenses.user.User;
import np.groupexpenses.user.UserLookup;
import np.groupexpenses.user.UserSummary;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.security.SecureRandom;
import java.time.Instant;
import java.util.*;

/**
 * Spaces: communities with text channels and voice rooms. A channel is a chat group (kind CHANNEL or VOICE), so the
 * whole chat works in it; the space keeps who belongs and every member is kept in every channel.
 */
@Service
@RequiredArgsConstructor
public class SpaceService {
    public static final int MAX_SPACES = 50, MAX_CHANNELS = 40, MAX_MEMBERS = 500;
    private static final String CODE_CHARS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";

    private final SpaceRepository spaces;
    private final SpaceMemberRepository members;
    private final SpaceChannelRepository channels;
    private final GroupRepository groups;
    private final MembershipRepository memberships;
    private final GroupAccess access;
    private final GroupService groupService;
    private final MessageRepository messages;
    private final np.groupexpenses.chat.ChatRead.Repo reads;
    private final ChatService chat;
    private final RoomService rooms;
    private final UserLookup users;
    private final SecureRandom random = new SecureRandom();

    public record SpaceIn(String name, String emoji, String color, String description) {}
    public record ChannelIn(String name, String kind, String topic) {}

    // ------------------------------------------------------------------ reading

    public List<Map<String, Object>> mine(Long userId) {
        Map<Long, Long> unread = groupService.unreadByGroup(userId);
        List<Map<String, Object>> out = new ArrayList<>();
        for (SpaceMember m : members.findByUserId(userId)) {
            Space s = spaces.findById(m.getSpaceId()).orElse(null);
            if (s == null) continue;
            Map<String, Object> v = card(s);
            v.put("role", m.getRole().name());
            long n = 0;
            boolean voiceLive = false;
            for (SpaceChannel c : channels.findBySpaceIdOrderByPositionAscIdAsc(s.getId())) {
                if (SpaceChannel.TEXT.equals(c.getKind())) n += unread.getOrDefault(c.getGroupId(), 0L);
                else if (!rooms.participants(c.getGroupId()).isEmpty()) voiceLive = true;
            }
            v.put("unreadCount", n);
            v.put("voiceLive", voiceLive);
            v.put("joinedAt", m.getJoinedAt());
            out.add(v);
        }
        out.sort(Comparator.comparing(v -> String.valueOf(v.get("joinedAt"))));
        return out;
    }

    public Map<String, Object> detail(Long userId, Long spaceId) {
        SpaceMember me = member(spaceId, userId);
        Space s = space(spaceId);
        Map<Long, Long> unread = groupService.unreadByGroup(userId);
        Map<String, Object> v = card(s);
        v.put("role", me.getRole().name());
        v.put("inviteCode", s.getInviteCode());
        List<Map<String, Object>> list = new ArrayList<>();
        for (SpaceChannel c : channels.findBySpaceIdOrderByPositionAscIdAsc(spaceId)) {
            Map<String, Object> x = channel(c);
            if (SpaceChannel.TEXT.equals(c.getKind())) {
                x.put("unreadCount", unread.getOrDefault(c.getGroupId(), 0L));
                messages.findFirstByGroupIdOrderByIdDesc(c.getGroupId()).map(Message::getCreatedAt).ifPresent(t -> x.put("lastActivityAt", t));
            } else {
                x.put("participants", rooms.participants(c.getGroupId()));
            }
            list.add(x);
        }
        v.put("channels", list);
        List<SpaceMember> all = members.findBySpaceId(spaceId);
        Map<Long, UserSummary> people = users.summaries(all.stream().map(SpaceMember::getUserId).toList());
        List<Map<String, Object>> ms = new ArrayList<>();
        for (SpaceMember m : all) {
            UserSummary u = people.get(m.getUserId());
            if (u == null) continue;
            ms.add(Map.of("user", u, "role", m.getRole().name(), "joinedAt", m.getJoinedAt()));
        }
        ms.sort(Comparator.comparing((Map<String, Object> x) -> roleOrder((String) x.get("role")))
                .thenComparing(x -> ((UserSummary) x.get("user")).name().toLowerCase()));
        v.put("members", ms);
        return v;
    }

    /** What an invite code opens, so the app can ask "Join <space>?" first. */
    public Map<String, Object> preview(Long userId, String code) {
        Space s = byCode(code);
        Map<String, Object> v = card(s);
        v.put("joined", members.findBySpaceIdAndUserId(s.getId(), userId).isPresent());
        return v;
    }

    // ------------------------------------------------------------------ spaces

    @Transactional
    public Map<String, Object> create(Long userId, SpaceIn in) {
        if (members.findByUserId(userId).size() >= MAX_SPACES) throw ApiException.bad("TOO_MANY", "You're in " + MAX_SPACES + " spaces already.");
        Space s = new Space();
        s.setOwnerId(userId);
        apply(s, in, true);
        s.setInviteCode(newCode());
        s = spaces.save(s);
        SpaceMember m = new SpaceMember();
        m.setSpaceId(s.getId());
        m.setUserId(userId);
        m.setRole(SpaceMember.Role.OWNER);
        members.save(m);
        addChannel(userId, s, new ChannelIn("general", SpaceChannel.TEXT, "Say hello 👋"), false);
        addChannel(userId, s, new ChannelIn("Lounge", SpaceChannel.VOICE, null), false);
        return detail(userId, s.getId());
    }

    @Transactional
    public Map<String, Object> update(Long userId, Long spaceId, SpaceIn in) {
        manager(spaceId, userId);
        Space s = space(spaceId);
        apply(s, in, false);
        spaces.save(s);
        return detail(userId, spaceId);
    }

    @Transactional
    public Map<String, Object> delete(Long userId, Long spaceId) {
        SpaceMember me = member(spaceId, userId);
        if (me.getRole() != SpaceMember.Role.OWNER) throw ApiException.forbidden("Only the space's owner can delete it.");
        for (SpaceChannel c : channels.findBySpaceIdOrderByPositionAscIdAsc(spaceId)) closeChannel(c);
        members.deleteAll(members.findBySpaceId(spaceId));
        spaces.deleteById(spaceId);
        return Map.of("deleted", true);
    }

    @Transactional
    public Map<String, Object> join(Long userId, String code) {
        Space s = byCode(code);
        if (members.findBySpaceIdAndUserId(s.getId(), userId).isPresent()) return detail(userId, s.getId());
        if (members.findByUserId(userId).size() >= MAX_SPACES) throw ApiException.bad("TOO_MANY", "You're in " + MAX_SPACES + " spaces already.");
        if (members.countBySpaceId(s.getId()) >= MAX_MEMBERS) throw ApiException.bad("FULL", "This space is full.");
        enroll(s, userId, null);
        return detail(userId, s.getId());
    }

    /** Add people I already chat with (the same rule as adding to a group); anyone else joins with the invite code. */
    @Transactional
    public Map<String, Object> addPeople(Long userId, Long spaceId, List<Long> ids) {
        member(spaceId, userId);
        Space s = space(spaceId);
        if (ids == null || ids.isEmpty()) return detail(userId, spaceId);
        if (ids.size() > 50) throw ApiException.bad("TOO_MANY", "Add up to 50 people at a time.");
        Set<Long> known = knownTo(userId);
        for (Long id : new LinkedHashSet<>(ids)) {
            if (id == null || id.equals(userId) || !known.contains(id)) continue;
            if (members.findBySpaceIdAndUserId(spaceId, id).isPresent()) continue;
            if (members.countBySpaceId(spaceId) >= MAX_MEMBERS) break;
            User u = users.get(id);
            if (u.getDeletedAt() != null || u.getSuspendedAt() != null || u.isOfficial()) continue;
            enroll(s, id, userId);
        }
        return detail(userId, spaceId);
    }

    @Transactional
    public Map<String, Object> leave(Long userId, Long spaceId) {
        SpaceMember me = member(spaceId, userId);
        if (me.getRole() == SpaceMember.Role.OWNER) {
            if (members.countBySpaceId(spaceId) > 1) throw ApiException.bad("OWNER", "Make someone else the owner before you leave, or delete the space.");
            return delete(userId, spaceId);
        }
        drop(me);
        return Map.of("left", true);
    }

    @Transactional
    public Map<String, Object> removeMember(Long userId, Long spaceId, Long otherId) {
        SpaceMember me = manager(spaceId, userId);
        SpaceMember them = members.findBySpaceIdAndUserId(spaceId, otherId).orElseThrow(() -> ApiException.notFound("Member"));
        if (them.getRole() == SpaceMember.Role.OWNER || (them.getRole() == SpaceMember.Role.ADMIN && me.getRole() != SpaceMember.Role.OWNER)) {
            throw ApiException.forbidden("You can't remove them.");
        }
        drop(them);
        return detail(userId, spaceId);
    }

    @Transactional
    public Map<String, Object> setRole(Long userId, Long spaceId, Long otherId, String role) {
        SpaceMember me = member(spaceId, userId);
        if (me.getRole() != SpaceMember.Role.OWNER) throw ApiException.forbidden("Only the owner can change roles.");
        SpaceMember them = members.findBySpaceIdAndUserId(spaceId, otherId).orElseThrow(() -> ApiException.notFound("Member"));
        if (them.getUserId().equals(userId)) throw ApiException.bad("SELF", "Pick someone else.");
        SpaceMember.Role r;
        try { r = SpaceMember.Role.valueOf(String.valueOf(role).toUpperCase()); } catch (IllegalArgumentException e) { throw ApiException.bad("ROLE", "Unknown role."); }
        if (r == SpaceMember.Role.OWNER) {
            me.setRole(SpaceMember.Role.ADMIN);
            members.save(me);
            Space s = space(spaceId);
            s.setOwnerId(otherId);
            spaces.save(s);
            syncRole(spaceId, me);
        }
        them.setRole(r);
        members.save(them);
        syncRole(spaceId, them);
        return detail(userId, spaceId);
    }

    @Transactional
    public Map<String, Object> resetInvite(Long userId, Long spaceId) {
        manager(spaceId, userId);
        Space s = space(spaceId);
        s.setInviteCode(newCode());
        spaces.save(s);
        return detail(userId, spaceId);
    }

    // ------------------------------------------------------------------ channels

    @Transactional
    public Map<String, Object> createChannel(Long userId, Long spaceId, ChannelIn in) {
        manager(spaceId, userId);
        Space s = space(spaceId);
        if (channels.findBySpaceIdOrderByPositionAscIdAsc(spaceId).size() >= MAX_CHANNELS) throw ApiException.bad("TOO_MANY", "A space can have up to " + MAX_CHANNELS + " channels.");
        SpaceChannel c = addChannel(userId, s, in, true);
        return Map.of("channel", channel(c), "space", detail(userId, spaceId));
    }

    @Transactional
    public Map<String, Object> updateChannel(Long userId, Long spaceId, Long channelId, ChannelIn in) {
        manager(spaceId, userId);
        SpaceChannel c = channelOf(spaceId, channelId);
        if (in.name() != null) c.setName(channelName(in.name(), c.getKind()));
        if (in.topic() != null) c.setTopic(in.topic().isBlank() ? null : cut(in.topic().trim(), 200));
        channels.save(c);
        Group g = access.group(c.getGroupId());
        g.setName(c.getName());
        g.setDescription(c.getTopic());
        groups.save(g);
        return detail(userId, spaceId);
    }

    @Transactional
    public Map<String, Object> deleteChannel(Long userId, Long spaceId, Long channelId) {
        manager(spaceId, userId);
        SpaceChannel c = channelOf(spaceId, channelId);
        long texts = channels.findBySpaceIdOrderByPositionAscIdAsc(spaceId).stream().filter(x -> SpaceChannel.TEXT.equals(x.getKind())).count();
        if (SpaceChannel.TEXT.equals(c.getKind()) && texts <= 1) throw ApiException.bad("LAST", "A space needs at least one text channel.");
        closeChannel(c);
        return detail(userId, spaceId);
    }

    // ------------------------------------------------------------------ helpers

    private SpaceChannel addChannel(Long userId, Space s, ChannelIn in, boolean announce) {
        String kind = SpaceChannel.VOICE.equalsIgnoreCase(String.valueOf(in.kind())) ? SpaceChannel.VOICE : SpaceChannel.TEXT;
        String name = channelName(in.name(), kind);
        Group g = new Group();
        g.setName(name);
        g.setDescription(in.topic() == null || in.topic().isBlank() ? null : cut(in.topic().trim(), 200));
        g.setKind(SpaceChannel.VOICE.equals(kind) ? "VOICE" : "CHANNEL");
        g.setCreatedBy(userId);
        g = groups.save(g);
        SpaceChannel c = new SpaceChannel();
        c.setSpaceId(s.getId());
        c.setGroupId(g.getId());
        c.setName(name);
        c.setKind(kind);
        c.setTopic(g.getDescription());
        c.setPosition(channels.findBySpaceIdOrderByPositionAscIdAsc(s.getId()).stream().mapToInt(SpaceChannel::getPosition).max().orElse(0) + 1);
        c = channels.save(c);
        Instant joined = Instant.now().minusSeconds(1);
        for (SpaceMember m : members.findBySpaceId(s.getId())) addTo(g.getId(), m, joined);
        if (SpaceChannel.TEXT.equals(kind)) {
            chat.system(g.getId(), null, announce ? users.get(userId).firstName() + " created #" + name : "Welcome to #" + name + " in " + s.getName(), userId);
        }
        return c;
    }

    private void enroll(Space s, Long userId, Long addedBy) {
        SpaceMember m = new SpaceMember();
        m.setSpaceId(s.getId());
        m.setUserId(userId);
        m.setRole(SpaceMember.Role.MEMBER);
        members.save(m);
        String who = users.get(userId).firstName();
        String text = addedBy == null ? who + " joined the space" : users.get(addedBy).firstName() + " added " + who;
        boolean said = false;
        for (SpaceChannel c : channels.findBySpaceIdOrderByPositionAscIdAsc(s.getId())) {
            // Like Discord: a newcomer sees the channel's history, already read.
            addTo(c.getGroupId(), m, access.group(c.getGroupId()).getCreatedAt().minusSeconds(1));
            long upTo = messages.findFirstByGroupIdOrderByIdDesc(c.getGroupId()).map(Message::getId).orElse(0L);
            if (upTo > 0) {
                var read = reads.findByGroupIdAndUserId(c.getGroupId(), userId).orElseGet(np.groupexpenses.chat.ChatRead::new);
                read.setGroupId(c.getGroupId());
                read.setUserId(userId);
                read.setLastReadId(Math.max(read.getLastReadId(), upTo));
                read.setUpdatedAt(Instant.now());
                reads.save(read);
            }
            if (!said && SpaceChannel.TEXT.equals(c.getKind())) {
                chat.system(c.getGroupId(), null, "👋 " + text, userId);
                said = true;
            }
        }
    }

    private void addTo(Long groupId, SpaceMember sm, Instant joined) {
        Membership m = memberships.findByGroupIdAndUserId(groupId, sm.getUserId()).orElseGet(Membership::new);
        m.setGroupId(groupId);
        m.setUserId(sm.getUserId());
        m.setRole(groupRole(sm.getRole()));
        m.setStatus(Membership.Status.ACTIVE);
        m.setJoinedAt(joined);
        m.setLeftAt(null);
        memberships.save(m);
    }

    private void drop(SpaceMember sm) {
        for (SpaceChannel c : channels.findBySpaceIdOrderByPositionAscIdAsc(sm.getSpaceId())) {
            memberships.findByGroupIdAndUserId(c.getGroupId(), sm.getUserId()).ifPresent(m -> {
                m.setStatus(Membership.Status.LEFT);
                m.setLeftAt(Instant.now());
                memberships.save(m);
            });
            rooms.kick(c.getGroupId(), sm.getUserId());
        }
        members.delete(sm);
    }

    private void syncRole(Long spaceId, SpaceMember sm) {
        for (SpaceChannel c : channels.findBySpaceIdOrderByPositionAscIdAsc(spaceId)) {
            memberships.findByGroupIdAndUserId(c.getGroupId(), sm.getUserId()).ifPresent(m -> {
                m.setRole(groupRole(sm.getRole()));
                memberships.save(m);
            });
        }
    }

    private void closeChannel(SpaceChannel c) {
        Group g = access.group(c.getGroupId());
        g.setArchivedAt(Instant.now());
        groups.save(g);
        for (Membership m : memberships.findByGroupIdAndStatus(g.getId(), Membership.Status.ACTIVE)) {
            m.setStatus(Membership.Status.LEFT);
            m.setLeftAt(Instant.now());
            memberships.save(m);
            rooms.kick(g.getId(), m.getUserId());
        }
        channels.delete(c);
    }

    private static Membership.Role groupRole(SpaceMember.Role r) {
        return r == SpaceMember.Role.OWNER ? Membership.Role.OWNER : r == SpaceMember.Role.ADMIN ? Membership.Role.ADMIN : Membership.Role.MEMBER;
    }

    private static int roleOrder(String r) { return "OWNER".equals(r) ? 0 : "ADMIN".equals(r) ? 1 : 2; }

    private Set<Long> knownTo(Long userId) {
        Set<Long> ids = new HashSet<>();
        for (Membership m : memberships.findByUserId(userId)) {
            if (!m.isActive()) continue;
            for (Membership o : memberships.findByGroupIdAndStatus(m.getGroupId(), Membership.Status.ACTIVE)) ids.add(o.getUserId());
        }
        return ids;
    }

    private void apply(Space s, SpaceIn in, boolean creating) {
        if (in == null) throw ApiException.bad("NAME", "Give the space a name.");
        if (creating || in.name() != null) {
            String n = in.name() == null ? "" : in.name().trim().replaceAll("\\s+", " ");
            if (n.length() < 2 || n.length() > 60) throw ApiException.bad("NAME", "Use 2 to 60 characters for the name.");
            s.setName(n);
        }
        if (in.emoji() != null) s.setEmoji(in.emoji().isBlank() ? null : cut(in.emoji().trim(), 16));
        if (in.color() != null) {
            String c = in.color().trim();
            if (!c.isEmpty() && !c.matches("#[0-9a-fA-F]{6}")) throw ApiException.bad("COLOR", "Pick a colour.");
            s.setColor(c.isEmpty() ? null : c);
        }
        if (in.description() != null) s.setDescription(in.description().isBlank() ? null : cut(in.description().trim(), 200));
    }

    private static String channelName(String raw, String kind) {
        String n = raw == null ? "" : raw.trim();
        if (SpaceChannel.TEXT.equals(kind)) {
            n = n.toLowerCase(Locale.ROOT).replaceFirst("^#+", "").replaceAll("[\\s_]+", "-").replaceAll("[^\\p{L}\\p{N}\\-]", "").replaceAll("-{2,}", "-");
            n = n.replaceAll("^-|-$", "");
        } else {
            n = n.replaceAll("\\s+", " ");
        }
        if (n.isEmpty() || n.length() > 40) throw ApiException.bad("NAME", "Use 1 to 40 characters for the channel name.");
        return n;
    }

    private static String cut(String s, int max) { return s.length() <= max ? s : s.substring(0, max); }

    private String newCode() {
        for (int tries = 0; tries < 20; tries++) {
            StringBuilder b = new StringBuilder();
            for (int i = 0; i < 8; i++) b.append(CODE_CHARS.charAt(random.nextInt(CODE_CHARS.length())));
            if (spaces.findByInviteCode(b.toString()).isEmpty()) return b.toString();
        }
        throw new IllegalStateException("no invite code");
    }

    private Space byCode(String code) {
        String c = code == null ? "" : code.trim().toUpperCase(Locale.ROOT);
        int slash = c.lastIndexOf('/');
        if (slash >= 0) c = c.substring(slash + 1);
        if (!c.matches("[A-Z0-9]{6,16}")) throw ApiException.notFound("Invite");
        return spaces.findByInviteCode(c).orElseThrow(() -> ApiException.notFound("Invite"));
    }

    private Map<String, Object> card(Space s) {
        Map<String, Object> v = new LinkedHashMap<>();
        v.put("id", s.getId());
        v.put("name", s.getName());
        v.put("emoji", s.getEmoji());
        v.put("color", s.getColor());
        v.put("description", s.getDescription());
        v.put("ownerId", s.getOwnerId());
        v.put("memberCount", members.countBySpaceId(s.getId()));
        return v;
    }

    private Map<String, Object> channel(SpaceChannel c) {
        Map<String, Object> x = new LinkedHashMap<>();
        x.put("id", c.getId());
        x.put("groupId", c.getGroupId());
        x.put("name", c.getName());
        x.put("kind", c.getKind());
        x.put("topic", c.getTopic());
        x.put("position", c.getPosition());
        return x;
    }

    private Space space(Long id) { return spaces.findById(id).orElseThrow(() -> ApiException.notFound("Space")); }

    private SpaceMember member(Long spaceId, Long userId) {
        return members.findBySpaceIdAndUserId(spaceId, userId).orElseThrow(() -> ApiException.notFound("Space"));
    }

    private SpaceMember manager(Long spaceId, Long userId) {
        SpaceMember m = member(spaceId, userId);
        if (!m.canManage()) throw ApiException.forbidden("Only the space's owner or an admin can do this.");
        return m;
    }

    private SpaceChannel channelOf(Long spaceId, Long channelId) {
        SpaceChannel c = channels.findById(channelId).orElseThrow(() -> ApiException.notFound("Channel"));
        if (!c.getSpaceId().equals(spaceId)) throw ApiException.notFound("Channel");
        return c;
    }
}
