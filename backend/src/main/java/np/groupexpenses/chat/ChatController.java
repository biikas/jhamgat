package np.groupexpenses.chat;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.common.Auth;
import np.groupexpenses.expense.ExpenseAccess;
import np.groupexpenses.expense.ExpenseService;
import np.groupexpenses.file.FileService;
import np.groupexpenses.file.StoredFile;
import np.groupexpenses.group.GroupAccess;
import np.groupexpenses.group.Membership;
import np.groupexpenses.outing.OutingRepository;
import np.groupexpenses.outing.OutingService;
import np.groupexpenses.user.UserLookup;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;

import java.time.Instant;
import java.util.*;

@RestController
@RequestMapping("/api")
@RequiredArgsConstructor
public class ChatController {
    private static final Set<String> EMOJI = Set.of("👍", "❤️", "😂", "🎉", "😮", "🙏", "🪁", "🪔", "🇳🇵", "🥟", "🔥", "😢");
    private static final java.util.regex.Pattern STICKER = java.util.regex.Pattern.compile("[a-z0-9_]{1,32}");

    private final np.groupexpenses.story.StoryService stories;
    private final MessageRepository messages;
    private final ReactionRepository reactions;
    private final ChatService chat;
    private final GroupAccess access;
    private final UserLookup users;
    private final OutingRepository outings;
    private final OutingService outingService;
    private final ExpenseService expenseService;
    private final ExpenseAccess expenseAccess;
    private final FileService files;
    private final np.groupexpenses.support.SupportEntities.BlockRepository blocks;
    private final np.groupexpenses.official.OfficialThreads official;
    private final ChatRead.Repo reads;
    private final np.groupexpenses.group.MembershipRepository memberships;
    private final np.groupexpenses.activity.ActivityRepository activity;
    private final ChatSignals signals;
    private final np.groupexpenses.user.Presence presence;
    private final MessageHidden.Repo hidden;
    private final np.groupexpenses.game.GameController gameCards;
    private final np.groupexpenses.game.GameEntities.GameRepository gameRepo;
    private final org.springframework.beans.factory.ObjectProvider<np.groupexpenses.poll.PollController> polls;
    private final np.groupexpenses.premium.PremiumService premium;

    public record Send(String body, Long outingId, Long replyToId, String clientId, Long imageFileId, String sticker, List<Long> mentionIds, String gif,
                       Long videoFileId, Long voiceFileId, Integer mediaSeconds, String effect) {}
    public record Edit(String body) {}
    public record React(String emoji) {}
    public record Read(Long messageId) {}
    public record Typing(Boolean typing) {}

    /** The chat is on screen up to this message: it and everything before it count as seen. */
    @PostMapping("/groups/{gid}/read")
    @Transactional
    public Map<String, Object> read(@Auth Long userId, @PathVariable Long gid, @RequestBody Read in) {
        access.requireActive(gid, userId);
        Message m = messages.findById(in.messageId()).filter(x -> x.getGroupId().equals(gid)).orElseThrow(() -> ApiException.notFound("Message"));
        ChatRead r = reads.findByGroupIdAndUserId(gid, userId).orElseGet(() -> {
            ChatRead n = new ChatRead();
            n.setGroupId(gid);
            n.setUserId(userId);
            return n;
        });
        if (m.getId() > r.getLastReadId()) {
            r.setLastReadId(m.getId());
            r.setUpdatedAt(java.time.Instant.now());
            reads.save(r);
            // Reading the chat also clears its message notifications.
            activity.findByUserIdAndGroupIdAndCategoryAndUnreadTrueOrderByCreatedAtDesc(userId, gid, "MESSAGES")
                    .forEach(a -> { a.setUnread(false); activity.save(a); });
            signals.changed(gid); // the sender's ticks turn "seen"
        }
        return Map.of("lastReadId", r.getLastReadId());
    }

    /** Who in the group has seen one of your messages, and who hasn't yet. Only the sender can ask. */
    @GetMapping("/messages/{id}/seen")
    public Map<String, Object> seen(@Auth Long userId, @PathVariable Long id) {
        Message m = messages.findById(id).orElseThrow(() -> ApiException.notFound("Message"));
        access.requireActive(m.getGroupId(), userId);
        if (!userId.equals(m.getSenderId())) throw ApiException.forbidden("You can see who read your own messages.");
        Map<Long, ChatRead> byUser = new HashMap<>();
        reads.findByGroupId(m.getGroupId()).forEach(r -> byUser.put(r.getUserId(), r));
        List<Object> seen = new ArrayList<>(), notSeen = new ArrayList<>();
        for (Membership mem : recipients(m)) {
            ChatRead r = byUser.get(mem.getUserId());
            boolean s = r != null && r.getLastReadId() >= m.getId();
            Map<String, Object> row = new LinkedHashMap<>();
            row.put("user", users.summary(mem.getUserId()));
            if (s) row.put("readUpTo", r.getUpdatedAt());
            (s ? seen : notSeen).add(row);
        }
        return Map.of("seen", seen, "notSeen", notSeen);
    }

    /** Members who should see a message: active, not the sender, and already in the group when it was sent. */
    private List<Membership> recipients(Message m) {
        return memberships.findByGroupIdAndStatus(m.getGroupId(), Membership.Status.ACTIVE).stream()
                .filter(x -> !x.getUserId().equals(m.getSenderId()))
                .filter(x -> x.getJoinedAt() == null || !x.getJoinedAt().isAfter(m.getCreatedAt()))
                .toList();
    }

    /**
     * Live updates for an open chat: waits until something changes after [since] (a new message, an edit, a
     * reaction, a read receipt or someone typing), then returns the new version, the newest message id, who's typing
     * and who's online. Answers within 25 s even if nothing happened.
     */
    @GetMapping("/groups/{gid}/events")
    public org.springframework.web.context.request.async.DeferredResult<Map<String, Object>> events(@Auth Long userId, @PathVariable Long gid,
                                                                                                    @RequestParam(required = false) Long since) {
        access.requireActive(gid, userId);
        return signals.await(gid, userId, since);
    }

    /** "typing…": the app says so every few seconds while someone types, and false when they stop or send. */
    @PostMapping("/groups/{gid}/typing")
    public Map<String, Object> typing(@Auth Long userId, @PathVariable Long gid, @RequestBody Typing in) {
        access.requireActive(gid, userId);
        signals.typing(gid, userId, Boolean.TRUE.equals(in.typing()));
        return Map.of("ok", true);
    }

    @GetMapping("/groups/{gid}/messages")
    public List<Map<String, Object>> list(@Auth Long userId, @PathVariable Long gid,
                                          @RequestParam(required = false) Long outingId,
                                          @RequestParam(required = false) Long afterId,
                                          @RequestParam(required = false) Long beforeId) {
        Membership m = access.requireActive(gid, userId);
        if (outingId != null) {
            outings.findById(outingId).filter(o -> o.getGroupId().equals(gid)).orElseThrow(() -> ApiException.notFound("Outing"));
        }
        List<Message> list = outingId == null && afterId == null && beforeId != null
                // Older history, when someone scrolls up past what's loaded.
                ? messages.findTop50ByGroupIdAndIdLessThanAndCreatedAtAfterOrderByIdDesc(gid, beforeId, m.getJoinedAt())
                : outingId == null && afterId != null
                // Only what's new: the live chat asks for this after every change, so keep it to the new rows.
                ? messages.findTop100ByGroupIdAndIdGreaterThanAndCreatedAtAfterOrderByIdDesc(gid, afterId, m.getJoinedAt())
                : outingId == null
                ? messages.findTop100ByGroupIdAndCreatedAtAfterOrderByIdDesc(gid, m.getJoinedAt())
                : messages.findTop100ByOutingIdAndCreatedAtAfterOrderByIdDesc(outingId, m.getJoinedAt());
        List<Message> ordered = new ArrayList<>(list);
        Collections.reverse(ordered);
        if (afterId != null) ordered = ordered.stream().filter(x -> x.getId() > afterId).toList();
        ordered = visible(userId, gid, ordered);
        // The newest message someone else sent has reached this phone.
        ordered.stream().filter(x -> x.getSenderId() != null && !x.getSenderId().equals(userId)).reduce((a, b) -> b)
                .ifPresent(x -> signals.delivered(gid, userId, x.getId()));
        return render(userId, ordered);
    }

    /** Find words in this chat (only what the person can see: since they joined, not deleted). */
    @GetMapping("/groups/{gid}/messages/search")
    public List<Map<String, Object>> search(@Auth Long userId, @PathVariable Long gid, @RequestParam String q) {
        Membership m = access.requireActive(gid, userId);
        String t = q == null ? "" : q.strip();
        if (t.length() < 2) return List.of();
        if (t.length() > 60) t = t.substring(0, 60);
        String like = t.replace("!", "!!").replace("%", "!%").replace("_", "!_");
        List<Message> found = messages.search(gid, m.getJoinedAt(), like, org.springframework.data.domain.PageRequest.of(0, 50))
                .stream().filter(x -> x.getKind() != Message.Kind.SYSTEM).toList();
        return render(userId, visible(userId, gid, found));
    }

    @PostMapping("/groups/{gid}/messages")
    @Transactional
    public Map<String, Object> send(@Auth Long userId, @PathVariable Long gid, @RequestBody Send in) {
        Membership me = access.requireActive(gid, userId);
        // The Jhamgat chat is announcements only: the team posts from the admin portal, people read.
        if (official.isOfficialThread(access.group(gid)) && !official.isOfficial(userId)) {
            throw ApiException.forbidden("Only Jhamgat can send messages in this chat.");
        }
        if (in.replyToId() != null) {
            messages.findById(in.replyToId())
                    .filter(r -> r.getGroupId().equals(gid) && !r.getCreatedAt().isBefore(me.getJoinedAt()))
                    .orElseThrow(() -> ApiException.notFound("Message"));
        }
        if (in.clientId() != null) {
            Optional<Message> dup = messages.findBySenderIdAndClientId(userId, in.clientId());
            if (dup.isPresent()) return render(userId, List.of(dup.get())).get(0);
        }
        int media = (in.imageFileId() != null ? 1 : 0) + (in.videoFileId() != null ? 1 : 0) + (in.voiceFileId() != null ? 1 : 0);
        if (media > 1) throw ApiException.bad("MEDIA", "Send one photo, video or voice message at a time.");
        Message.Kind mediaKind = in.videoFileId() != null ? Message.Kind.VIDEO : in.voiceFileId() != null ? Message.Kind.VOICE : Message.Kind.IMAGE;
        Long fileId = in.videoFileId() != null ? in.videoFileId() : in.voiceFileId() != null ? in.voiceFileId() : in.imageFileId();
        boolean hasImage = fileId != null;
        String gif = in.gif() == null || in.gif().isBlank() ? null : in.gif().trim();
        if (gif != null && (hasImage || in.sticker() != null || !GifController.valid(gif))) throw ApiException.bad("GIF", "That GIF isn't available.");
        String effect = in.effect() == null || in.effect().isBlank() ? null : in.effect().trim();
        if (effect != null) {
            if (hasImage || gif != null || in.sticker() != null) throw ApiException.bad("EFFECT", "Send an effect on its own.");
            premium.useEffect(userId, effect);
        }
        if (!hasImage && gif == null && effect == null && (in.body() == null || in.body().isBlank())) throw ApiException.bad("EMPTY", "Type a message.");
        if (in.body() != null && in.body().length() > 2000) throw ApiException.bad("TOO_LONG", "Messages can be up to 2,000 characters.");
        if (in.outingId() != null) outings.findById(in.outingId()).filter(o -> o.getGroupId().equals(gid)).orElseThrow(() -> ApiException.notFound("Outing"));
        if (hasImage) files.requireOwned(fileId, userId, switch (mediaKind) {
            case VIDEO -> StoredFile.Purpose.CHAT_VIDEO;
            case VOICE -> StoredFile.Purpose.CHAT_VOICE;
            default -> StoredFile.Purpose.CHAT_IMAGE;
        });
        if (in.sticker() != null && (hasImage || !STICKER.matcher(in.sticker()).matches())) throw ApiException.bad("STICKER", "That sticker isn't available.");
        // Only people in this chat can be mentioned.
        Set<Long> mentioned = new LinkedHashSet<>();
        if (in.mentionIds() != null && !in.mentionIds().isEmpty()) {
            Set<Long> active = new HashSet<>();
            memberships.findByGroupIdAndStatus(gid, Membership.Status.ACTIVE).forEach(x -> active.add(x.getUserId()));
            for (Long id : in.mentionIds()) if (id != null && !id.equals(userId) && active.contains(id) && mentioned.size() < 100) mentioned.add(id);
        }
        Message msg = new Message();
        msg.setGroupId(gid);
        msg.setOutingId(in.outingId());
        msg.setSenderId(userId);
        msg.setKind(hasImage ? mediaKind : Message.Kind.TEXT);
        String caption = in.body() == null || in.body().isBlank() ? null : in.body().trim();
        // Older apps don't know VIDEO and VOICE: they show this text instead.
        if (mediaKind == Message.Kind.VIDEO && hasImage && caption == null) caption = "🎥 Video";
        if (mediaKind == Message.Kind.VOICE && hasImage) caption = "🎤 Voice message";
        // An effect's body is readable text, so older apps show "⚡ brought thunder to the chat".
        msg.setBody(gif != null ? "GIF" : effect != null ? np.groupexpenses.premium.PremiumService.EFFECTS.get(effect) : caption);
        msg.setEffect(effect);
        if (hasImage && mediaKind != Message.Kind.IMAGE && in.mediaSeconds() != null) msg.setMediaSeconds(Math.max(0, Math.min(3600, in.mediaSeconds())));
        msg.setGif(gif);
        msg.setImageFileId(fileId);
        msg.setReplyToId(in.replyToId());
        msg.setClientId(in.clientId());
        msg.setSticker(in.sticker());
        msg.setMentionIds(mentioned.isEmpty() ? null : mentioned.stream().map(String::valueOf).collect(java.util.stream.Collectors.joining(",")));
        msg = messages.save(msg);
        signals.typing(gid, userId, false);
        signals.changed(gid);
        chat.notifyMessage(msg);
        return render(userId, List.of(msg)).get(0);
    }

    /** A Premium nudge (already counted) in a one-to-one chat: a styled card, a plain text line in older apps. */
    @Transactional
    public Map<String, Object> sendNudge(Long userId, Long gid, String template, String text) {
        access.requireActive(gid, userId);
        Message msg = new Message();
        msg.setGroupId(gid);
        msg.setSenderId(userId);
        msg.setKind(Message.Kind.TEXT);
        msg.setBody("👋 " + text);
        msg.setNudge(template);
        msg = messages.save(msg);
        signals.changed(gid);
        chat.notifyMessage(msg);
        return render(userId, List.of(msg)).get(0);
    }

    @PatchMapping("/messages/{id}")
    public Map<String, Object> edit(@Auth Long userId, @PathVariable Long id, @RequestBody Edit in) {
        Message m = messages.findById(id).orElseThrow(() -> ApiException.notFound("Message"));
        if (!userId.equals(m.getSenderId()) || m.getKind() != Message.Kind.TEXT || m.getEffect() != null || m.getNudge() != null || m.getSticker() != null || m.getGif() != null || m.getPollId() != null || m.getGameId() != null) throw ApiException.forbidden("You can only edit your own text messages.");
        if (m.getDeletedAt() != null) throw ApiException.conflict("DELETED", "This message was deleted.");
        if (in.body() == null || in.body().isBlank()) throw ApiException.bad("EMPTY", "Type a message.");
        m.setBody(in.body().trim());
        m.setEditedAt(Instant.now());
        signals.changed(m.getGroupId());
        return render(userId, List.of(messages.save(m))).get(0);
    }

    /** Deleting a plan or bill card removes it from chat only. The outing or bill itself is untouched. */
    @DeleteMapping("/messages/{id}")
    public Map<String, Object> delete(@Auth Long userId, @PathVariable Long id) {
        Message m = messages.findById(id).orElseThrow(() -> ApiException.notFound("Message"));
        Membership me = access.requireActive(m.getGroupId(), userId);
        if (!userId.equals(m.getSenderId()) && !me.canManage()) throw ApiException.forbidden("You can only delete your own messages.");
        m.setDeletedAt(Instant.now());
        m.setBody(null);
        m.setImageFileId(null);
        signals.changed(m.getGroupId());
        return render(userId, List.of(messages.save(m))).get(0);
    }

    /** "Delete for me": hides any message in a chat I'm in, only for me. */
    @PostMapping("/messages/{id}/hide")
    @Transactional
    public Map<String, Object> hide(@Auth Long userId, @PathVariable Long id) {
        Message m = messages.findById(id).orElseThrow(() -> ApiException.notFound("Message"));
        access.requireActive(m.getGroupId(), userId);
        if (!hidden.existsByMessageIdAndUserId(id, userId)) {
            MessageHidden h = new MessageHidden();
            h.setMessageId(id);
            h.setUserId(userId);
            hidden.save(h);
        }
        return Map.of("ok", true);
    }

    /**
     * "Delete chat" (one-to-one only): the whole conversation so far is gone for me and the chat leaves my list.
     * The other person keeps theirs; a new message starts it again, empty.
     */
    @PostMapping("/groups/{gid}/clear")
    @Transactional
    public Map<String, Object> clear(@Auth Long userId, @PathVariable Long gid) {
        access.requireActive(gid, userId);
        if (!access.group(gid).isDirect()) throw ApiException.bad("NOT_DIRECT", "Only one-to-one chats can be deleted. Leave the group instead.");
        if (official.isOfficialThread(access.group(gid))) throw ApiException.bad("OFFICIAL", "The Jhamgat chat can't be deleted. You can mute it.");
        long upTo = messages.findFirstByGroupIdOrderByIdDesc(gid).map(Message::getId).orElse(0L);
        ChatRead r = reads.findByGroupIdAndUserId(gid, userId).orElseGet(() -> {
            ChatRead n = new ChatRead();
            n.setGroupId(gid);
            n.setUserId(userId);
            return n;
        });
        r.setClearedUpTo(Math.max(r.getClearedUpTo(), upTo));
        r.setLastReadId(Math.max(r.getLastReadId(), upTo));
        r.setUpdatedAt(Instant.now());
        reads.save(r);
        return Map.of("ok", true, "clearedUpTo", upTo);
    }

    /** What this person still sees: after their "Delete chat" point and not deleted for them. */
    private List<Message> visible(Long userId, Long gid, List<Message> list) {
        if (list.isEmpty()) return list;
        long cleared = reads.findByGroupIdAndUserId(gid, userId).map(ChatRead::getClearedUpTo).orElse(0L);
        Set<Long> gone = new HashSet<>();
        hidden.findByUserIdAndMessageIdIn(userId, list.stream().map(Message::getId).toList()).forEach(h -> gone.add(h.getMessageId()));
        return list.stream().filter(x -> x.getId() > cleared && !gone.contains(x.getId())).toList();
    }

    @PostMapping("/messages/{id}/reactions")
    public Map<String, Object> react(@Auth Long userId, @PathVariable Long id, @RequestBody React in) {
        Message m = messages.findById(id).orElseThrow(() -> ApiException.notFound("Message"));
        access.requireActive(m.getGroupId(), userId);
        if (!EMOJI.contains(in.emoji())) throw ApiException.bad("EMOJI", "That reaction isn't available.");
        reactions.findByMessageIdAndUserIdAndEmoji(id, userId, in.emoji()).ifPresentOrElse(reactions::delete, () -> {
            Reaction r = new Reaction();
            r.setMessageId(id);
            r.setUserId(userId);
            r.setEmoji(in.emoji());
            reactions.save(r);
        });
        signals.changed(m.getGroupId());
        return render(userId, List.of(m)).get(0);
    }

    @PostMapping("/messages/{id}/pin")
    public Map<String, Object> pin(@Auth Long userId, @PathVariable Long id) {
        Message m = messages.findById(id).orElseThrow(() -> ApiException.notFound("Message"));
        Membership me = access.requireActive(m.getGroupId(), userId);
        if (!me.canManage() && !userId.equals(m.getSenderId())) throw ApiException.forbidden("Only admins can pin other people's messages.");
        m.setPinned(!m.isPinned());
        signals.changed(m.getGroupId());
        return render(userId, List.of(messages.save(m))).get(0);
    }

    private List<Map<String, Object>> render(Long viewerId, List<Message> list) {
        if (list.isEmpty()) return List.of();
        Set<Long> blocked = new HashSet<>();
        blocks.findByBlockerId(viewerId).forEach(b -> blocked.add(b.getBlockedId()));
        // Read receipts for the whole page at once.
        Long gid = list.get(0).getGroupId();
        Map<Long, Long> lastRead = new HashMap<>();
        reads.findByGroupId(gid).forEach(r -> lastRead.put(r.getUserId(), r.getLastReadId()));
        long myLastRead = lastRead.getOrDefault(viewerId, 0L);
        List<Membership> active = memberships.findByGroupIdAndStatus(gid, Membership.Status.ACTIVE);
        Map<Long, List<Reaction>> rx = new HashMap<>();
        reactions.findByMessageIdIn(list.stream().map(Message::getId).toList()).forEach(r -> rx.computeIfAbsent(r.getMessageId(), k -> new ArrayList<>()).add(r));
        // Everyone and every quoted message the page needs, in two queries instead of one or two per message.
        Map<Long, Message> replies = new HashMap<>();
        Set<Long> replyIds = new HashSet<>();
        list.forEach(m -> { if (m.getReplyToId() != null) replyIds.add(m.getReplyToId()); });
        if (!replyIds.isEmpty()) messages.findAllById(replyIds).forEach(r -> replies.put(r.getId(), r));
        Set<Long> people = new HashSet<>();
        for (Message m : list) {
            if (m.getSenderId() != null) people.add(m.getSenderId());
            people.addAll(m.mentions());
        }
        replies.values().forEach(r -> { if (r.getSenderId() != null) people.add(r.getSenderId()); });
        rx.values().forEach(l -> l.forEach(r -> people.add(r.getUserId())));
        Map<Long, np.groupexpenses.user.UserSummary> who = people.isEmpty() ? Map.of() : users.summaries(people);
        java.util.function.Function<Long, String> first = id -> {
            var u = who.get(id);
            if (u == null) return "";
            int sp = u.name().indexOf(' ');
            return sp > 0 ? u.name().substring(0, sp) : u.name();
        };
        List<Map<String, Object>> out = new ArrayList<>();
        for (Message m : list) {
            Map<String, Object> v = new LinkedHashMap<>();
            v.put("id", m.getId());
            v.put("groupId", m.getGroupId());
            v.put("outingId", m.getOutingId());
            v.put("kind", m.getKind());
            v.put("sender", m.getSenderId() == null ? null : who.containsKey(m.getSenderId()) ? who.get(m.getSenderId()) : users.summary(m.getSenderId()));
            v.put("mine", viewerId.equals(m.getSenderId()));
            v.put("deleted", m.getDeletedAt() != null);
            boolean hidden = m.getSenderId() != null && blocked.contains(m.getSenderId()) && (m.getKind() == Message.Kind.TEXT || m.getKind() == Message.Kind.IMAGE
                    || m.getKind() == Message.Kind.VIDEO || m.getKind() == Message.Kind.VOICE);
            v.put("blockedSender", hidden);
            v.put("body", m.getDeletedAt() != null || hidden ? null : m.getKind() == Message.Kind.SYSTEM ? chat.systemText(m, viewerId) : m.getBody());
            v.put("imageFileId", hidden ? null : m.getImageFileId());
            if (m.getMediaSeconds() != null) v.put("mediaSeconds", m.getMediaSeconds());
            v.put("edited", m.getEditedAt() != null);
            v.put("pinned", m.isPinned());
            v.put("sticker", m.getDeletedAt() != null || hidden ? null : m.getSticker());
            v.put("gif", m.getDeletedAt() != null || hidden ? null : m.getGif());
            if (m.getEffect() != null && m.getDeletedAt() == null && !hidden) v.put("effect", m.getEffect());
            if (m.getNudge() != null && m.getDeletedAt() == null && !hidden) v.put("nudge", m.getNudge());
            Set<Long> mentions = m.mentions();
            if (!mentions.isEmpty()) {
                v.put("mentions", mentions.stream().map(id -> Map.of("id", id, "name", first.apply(id))).toList());
                v.put("mentionsMe", mentions.contains(viewerId));
            }
            v.put("createdAt", m.getCreatedAt());
            v.put("clientId", m.getClientId());
            v.put("deliveryState", "SENT");
            if (m.getKind() != Message.Kind.SYSTEM && m.getDeletedAt() == null) {
                if (viewerId.equals(m.getSenderId())) {
                    int total = 0, seen = 0, delivered = 0;
                    for (Membership mem : active) {
                        if (mem.getUserId().equals(viewerId)) continue;
                        if (mem.getJoinedAt() != null && mem.getJoinedAt().isAfter(m.getCreatedAt())) continue;
                        total++;
                        boolean s = lastRead.getOrDefault(mem.getUserId(), 0L) >= m.getId();
                        if (s) seen++;
                        // Delivered: they've read it, or their app has been open since it was sent.
                        Instant at = presence.lastSeen(mem.getUserId());
                        if (s || signals.deliveredUpTo(gid, mem.getUserId()) >= m.getId() || (at != null && !at.isBefore(m.getCreatedAt()))) delivered++;
                    }
                    v.put("recipientCount", total);
                    v.put("deliveredCount", delivered);
                    v.put("seenCount", seen);
                } else {
                    v.put("unread", m.getId() > myLastRead);
                }
            }
            if (m.getStoryId() != null && m.getDeletedAt() == null && !hidden) v.put("story", stories.chatCard(viewerId, m.getStoryId()));
            if (m.getReplyToId() != null) {
                Optional.ofNullable(replies.get(m.getReplyToId())).filter(r -> r.getGroupId().equals(m.getGroupId())).ifPresent(r -> v.put("replyTo", Map.of("id", r.getId(),
                        "sender", r.getSenderId() == null ? "" : viewerId.equals(r.getSenderId()) ? "You" : first.apply(r.getSenderId()),
                        "snippet", r.getDeletedAt() != null ? "Deleted message" : r.getPollId() != null && r.getBody() != null ? r.getBody().lines().findFirst().orElse("📊 Poll") : r.getBody() == null ? "Photo" : r.getBody().length() > 60 ? r.getBody().substring(0, 57) + "…" : r.getBody())));
            }
            Map<String, long[]> counts = new LinkedHashMap<>();
            // Who reacted, per emoji ("You" first), so people can see it by tapping the reaction.
            Map<String, List<Map<String, Object>>> by = new LinkedHashMap<>();
            for (Reaction r : rx.getOrDefault(m.getId(), List.of())) {
                long[] c = counts.computeIfAbsent(r.getEmoji(), k -> new long[2]);
                c[0]++;
                boolean me = r.getUserId().equals(viewerId);
                if (me) c[1] = 1;
                var u = who.get(r.getUserId());
                Map<String, Object> person = new LinkedHashMap<>();
                person.put("id", r.getUserId());
                person.put("name", me ? "You" : u == null ? "Someone" : u.name());
                if (u != null) person.put("user", u);
                List<Map<String, Object>> l = by.computeIfAbsent(r.getEmoji(), k -> new ArrayList<>());
                if (me) l.add(0, person); else l.add(person);
            }
            v.put("reactions", counts.entrySet().stream().map(e -> Map.of("emoji", e.getKey(), "count", e.getValue()[0], "mine", e.getValue()[1] == 1,
                    "by", by.getOrDefault(e.getKey(), List.of()))).toList());
            if (m.getDeletedAt() == null && m.getPollId() != null && !hidden) {
                var poll = polls.getObject().card(viewerId, m.getPollId());
                if (poll != null) v.put("poll", poll);
            }
            if (m.getDeletedAt() == null && m.getGameId() != null) {
                gameRepo.findById(m.getGameId()).ifPresent(g -> v.put("game", gameCards.card(g, viewerId)));
            }
            if (m.getDeletedAt() == null && m.getRefId() != null) {
                if (m.getKind() == Message.Kind.PLAN) {
                    outings.findById(m.getRefId()).ifPresent(o -> v.put("plan", outingService.card(viewerId, o)));
                } else if (m.getKind() == Message.Kind.EXPENSE) {
                    var e = expenseAccess.get(m.getRefId());
                    if (expenseAccess.canView(e, viewerId)) v.put("expense", expenseService.card(viewerId, e));
                }
            }
            out.add(v);
        }
        return out;
    }
}
