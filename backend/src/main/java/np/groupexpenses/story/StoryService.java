package np.groupexpenses.story;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import np.groupexpenses.chat.ChatService;
import np.groupexpenses.chat.ChatSignals;
import np.groupexpenses.chat.Message;
import np.groupexpenses.chat.MessageRepository;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.common.AppSettings;
import np.groupexpenses.file.FileService;
import np.groupexpenses.file.StoredFile;
import np.groupexpenses.file.StoredFileRepository;
import np.groupexpenses.group.GroupService;
import np.groupexpenses.story.StoryEntities.*;
import np.groupexpenses.support.SupportEntities.BlockRepository;
import np.groupexpenses.user.User;
import np.groupexpenses.user.UserLookup;
import np.groupexpenses.user.UserRepository;
import np.groupexpenses.user.UserSummary;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Duration;
import java.time.Instant;
import java.util.*;

import static np.groupexpenses.story.StoryEntities.*;

/**
 * Stories, like Instagram: photos and videos (up to 10 s) for 24 hours. Shared with my contacts on Jhamgat, people
 * I choose, or my close friends. Viewers can react, answer a poll and reply; reactions and replies arrive in our
 * one-to-one chat. I see who viewed each story and when. After 24 hours the story, its files and its views are
 * removed. Early access: only phones in the {@link AppSettings#STORIES_PHONES} list can use stories.
 */
@Slf4j
@Service
@RequiredArgsConstructor
public class StoryService {
    static final Duration LIFETIME = Duration.ofHours(24);
    static final int MAX_PER_HOUR = 30;
    static final int MAX_ITEMS = 10;
    static final int MAX_AUDIENCE = 3000;
    static final int MAX_VIDEO_MS = 10_000;

    private final StoryRepository stories;
    private final StoryAudienceRepository audiences;
    private final StoryViewRepository views;
    private final StoryCloseFriendRepository closeFriends;
    private final StoryMuteRepository mutes;
    private final UserRepository userRepo;
    private final UserLookup users;
    private final BlockRepository blocks;
    private final FileService files;
    private final StoredFileRepository storedFiles;
    private final AppSettings settings;
    private final GroupService groups;
    private final MessageRepository messages;
    private final ChatService chat;
    private final ChatSignals signals;
    private final ObjectMapper json = new ObjectMapper();

    public record Item(String mediaType, Long fileId, Long overlayFileId, Integer trimStartMs, Integer durationMs,
                       String style, String caption, String stickers) {}
    public record CreateIn(List<Item> items, String audience, List<Long> audienceIds, Boolean allowReplies) {}

    // ------------------------------------------------------------------ access

    public boolean enabled(Long userId) {
        return userRepo.findById(userId).map(u -> u.getDeletedAt() == null && settings.listed(AppSettings.STORIES_PHONES, u.getPhone())).orElse(false);
    }

    private void requireEnabled(Long userId) {
        if (!enabled(userId)) throw ApiException.forbidden("Stories aren't available on your account yet.");
    }

    /** Not mine, not expired or deleted, shared with me, and nobody blocked anybody. */
    boolean canView(Long userId, Story s) {
        if (s.getDeletedAt() != null) return false;
        if (s.getAuthorId().equals(userId)) return true;
        if (!s.getExpiresAt().isAfter(Instant.now())) return false;
        if (PUBLIC.equals(s.getAudience())) return enabled(userId);
        if (blockedEitherWay(userId, s.getAuthorId())) return false;
        return audiences.existsByStoryIdAndUserId(s.getId(), userId) && enabled(userId);
    }

    /** A story photo, video or overlay (FileController). */
    public boolean canViewFile(Long userId, Long fileId) {
        return stories.usingFile(fileId).stream().anyMatch(s -> canView(userId, s));
    }

    private Story requireVisible(Long userId, Long id) {
        requireEnabled(userId);
        Story s = stories.findById(id).orElseThrow(() -> ApiException.notFound("Story"));
        if (!canView(userId, s)) throw ApiException.notFound("Story");
        return s;
    }

    private Story requireMine(Long userId, Long id) {
        Story s = stories.findById(id).filter(x -> x.getDeletedAt() == null).orElseThrow(() -> ApiException.notFound("Story"));
        if (!s.getAuthorId().equals(userId)) throw ApiException.notFound("Story");
        return s;
    }

    // ------------------------------------------------------------------ reading

    /** The story row on Home: mine first, then people with stories I haven't seen, newest first. */
    @Transactional(readOnly = true)
    public Map<String, Object> tray(Long userId) {
        Map<String, Object> out = new LinkedHashMap<>();
        if (!enabled(userId)) {
            out.put("enabled", false);
            return out;
        }
        Instant now = Instant.now();
        List<Story> mine = stories.liveBy(userId, now);
        Set<Long> muted = new HashSet<>();
        mutes.findByUserId(userId).forEach(m -> muted.add(m.getMutedId()));
        List<Story> theirs = stories.liveFor(userId, now).stream()
                .filter(s -> !blockedEitherWay(userId, s.getAuthorId())).toList();
        Map<Long, List<Story>> byAuthor = new LinkedHashMap<>();
        for (Story s : theirs) byAuthor.computeIfAbsent(s.getAuthorId(), k -> new ArrayList<>()).add(s);
        List<Story> all = new ArrayList<>(mine);
        all.addAll(theirs);
        Map<Long, Map<String, Object>> rendered = new HashMap<>();
        for (Map<String, Object> v : render(userId, all)) rendered.put((Long) v.get("id"), v);
        Map<Long, UserSummary> people = users.summaries(byAuthor.keySet());

        List<Map<String, Object>> rows = new ArrayList<>();
        List<Map<String, Object>> mutedRows = new ArrayList<>();
        for (var e : byAuthor.entrySet()) {
            List<Map<String, Object>> list = e.getValue().stream().map(s -> rendered.get(s.getId())).toList();
            boolean allSeen = list.stream().allMatch(v -> Boolean.TRUE.equals(v.get("seen")));
            Map<String, Object> row = new LinkedHashMap<>();
            row.put("user", people.get(e.getKey()));
            row.put("stories", list);
            row.put("allSeen", allSeen);
            row.put("closeFriends", e.getValue().stream().anyMatch(s -> CLOSE.equals(s.getAudience())));
            row.put("latestAt", e.getValue().get(e.getValue().size() - 1).getCreatedAt());
            row.put("muted", muted.contains(e.getKey()));
            (muted.contains(e.getKey()) ? mutedRows : rows).add(row);
        }
        Comparator<Map<String, Object>> order = Comparator.<Map<String, Object>, Boolean>comparing(r -> (Boolean) r.get("allSeen"))
                .thenComparing(r -> (Instant) r.get("latestAt"), Comparator.reverseOrder());
        rows.sort(order);
        mutedRows.sort(order);
        out.put("enabled", true);
        out.put("me", Map.of("user", users.summary(userId), "stories", mine.stream().map(s -> rendered.get(s.getId())).toList()));
        out.put("people", rows);
        out.put("muted", mutedRows);
        return out;
    }

    /** For the author: who viewed the story and when, their reaction and poll answer. Newest first. */
    @Transactional(readOnly = true)
    public Map<String, Object> viewers(Long userId, Long storyId) {
        Story s = requireMine(userId, storyId);
        List<StoryView> list = views.findByStoryIdOrderByCreatedAtDesc(storyId);
        Map<Long, UserSummary> who = users.summaries(list.stream().map(StoryView::getUserId).toList());
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("viewCount", list.size());
        m.put("audienceCount", audiences.countByStoryId(storyId));
        m.put("reactionCount", list.stream().filter(v -> v.getReaction() != null).count());
        m.put("poll", pollResults(s, list));
        m.put("viewers", list.stream().map(v -> {
            Map<String, Object> x = new LinkedHashMap<>();
            x.put("user", who.get(v.getUserId()));
            x.put("viewedAt", v.getCreatedAt());
            x.put("reaction", v.getReaction());
            x.put("reactedAt", v.getReactedAt());
            x.put("vote", v.getPollChoice());
            return x;
        }).toList());
        return m;
    }

    // ------------------------------------------------------------------ writing

    @Transactional
    public Map<String, Object> create(Long userId, CreateIn in) {
        requireEnabled(userId);
        List<Item> items = in.items() == null ? List.of() : in.items();
        if (items.isEmpty()) throw ApiException.bad("EMPTY", "Add a photo or video.");
        if (items.size() > MAX_ITEMS) throw ApiException.bad("TOO_MANY", "Add up to " + MAX_ITEMS + " photos or videos at a time.");
        if (stories.countByAuthorIdAndCreatedAtAfter(userId, Instant.now().minus(Duration.ofHours(1))) + items.size() > MAX_PER_HOUR) {
            throw ApiException.conflict("TOO_MANY_STORIES", "You've added a lot of stories in the last hour. Try again a bit later.");
        }
        String aud = in.audience() == null ? CONTACTS : in.audience().toUpperCase();
        List<Long> people = switch (aud) {
            case CONTACTS, SELECTED -> audienceOf(userId, in.audienceIds());
            case CLOSE -> audienceOf(userId, closeFriends.findByOwnerId(userId).stream().map(StoryCloseFriend::getFriendId).toList());
            default -> throw ApiException.bad("AUDIENCE_INVALID", "Choose who can see your story.");
        };
        if (people.isEmpty()) {
            throw ApiException.bad("AUDIENCE_EMPTY", switch (aud) {
                case SELECTED -> "Choose at least one person to share with.";
                case CLOSE -> "Add people to your close friends first.";
                default -> "None of your contacts are on Jhamgat yet. Invite a few friends first.";
            });
        }
        Instant now = Instant.now();
        List<Story> made = new ArrayList<>();
        for (Item it : items) {
            Story s = new Story();
            s.setAuthorId(userId);
            String type = it.mediaType() == null ? PHOTO : it.mediaType().toUpperCase();
            if (PHOTO.equals(type)) {
                StoredFile f = files.requireOwned(it.fileId(), userId, StoredFile.Purpose.STORY_IMAGE);
                s.setFileId(f.getId());
                s.setDurationMs(clamp(it.durationMs(), 3000, 10_000, 5000));
            } else if (VIDEO.equals(type)) {
                StoredFile f = files.requireOwned(it.fileId(), userId, StoredFile.Purpose.STORY_VIDEO);
                s.setFileId(f.getId());
                s.setTrimStartMs(Math.max(0, it.trimStartMs() == null ? 0 : it.trimStartMs()));
                s.setDurationMs(clamp(it.durationMs(), 500, MAX_VIDEO_MS, MAX_VIDEO_MS));
                if (it.overlayFileId() != null) s.setOverlayFileId(files.requireOwned(it.overlayFileId(), userId, StoredFile.Purpose.STORY_IMAGE).getId());
                s.setStyle(trim(it.style(), 300));
            } else {
                throw ApiException.bad("MEDIA_INVALID", "Add a photo or video.");
            }
            s.setMediaType(type);
            s.setCaption(trim(it.caption(), 300));
            s.setStickers(validStickers(it.stickers()));
            s.setAudience(aud);
            s.setAllowReplies(in.allowReplies() == null || in.allowReplies());
            s.setCreatedAt(now);
            s.setExpiresAt(now.plus(LIFETIME));
            stories.save(s);
            for (Long id : people) audiences.save(new StoryAudience(s.getId(), id));
            made.add(s);
        }
        return Map.of("stories", render(userId, made), "audienceCount", people.size());
    }

    @Transactional
    public void delete(Long userId, Long storyId) {
        Story s = requireMine(userId, storyId);
        s.setDeletedAt(Instant.now());
        stories.save(s);
    }

    /** The story was on screen. Each person counts once; never the author. */
    @Transactional
    public Map<String, Object> view(Long userId, Long storyId) {
        Story s = requireVisible(userId, storyId);
        if (s.getAuthorId().equals(userId)) return Map.of("recorded", false);
        if (views.findByStoryIdAndUserId(storyId, userId).isPresent()) return Map.of("recorded", false);
        StoryView v = new StoryView();
        v.setStoryId(storyId);
        v.setUserId(userId);
        try {
            views.saveAndFlush(v);
        } catch (DataIntegrityViolationException dup) {
            return Map.of("recorded", false);
        }
        s.setViewCount((int) views.findByStoryId(storyId).size());
        stories.save(s);
        return Map.of("recorded", true);
    }

    /** A quick reaction: the author sees it on the story, and it arrives in our chat. */
    @Transactional
    public Map<String, Object> react(Long userId, Long storyId, String emoji) {
        Story s = requireOthers(userId, storyId);
        String e = emoji == null ? "" : emoji.trim();
        if (e.isEmpty() || e.length() > 16) throw ApiException.bad("EMOJI_INVALID", "Pick a reaction.");
        StoryView v = viewOf(storyId, userId);
        v.setReaction(e);
        v.setReactedAt(Instant.now());
        views.save(v);
        // Like Instagram: the emoji arrives on its own, under the story it was for.
        Long gid = sendToAuthor(userId, s, e);
        return Map.of("reaction", e, "groupId", gid);
    }

    /** A reply goes to our one-to-one chat, with the story shown above it. */
    @Transactional
    public Map<String, Object> reply(Long userId, Long storyId, String text) {
        Story s = requireOthers(userId, storyId);
        String body = text == null ? "" : text.trim();
        if (body.isEmpty()) throw ApiException.bad("EMPTY", "Type a reply.");
        if (body.length() > 1000) throw ApiException.bad("TOO_LONG", "Replies can be up to 1,000 characters.");
        viewOf(storyId, userId);
        return Map.of("groupId", sendToAuthor(userId, s, body));
    }

    /** A poll answer; it can be changed while the story is up. Returns the results, which voters may see. */
    @Transactional
    public Map<String, Object> vote(Long userId, Long storyId, Integer choice) {
        Story s = requireOthers(userId, storyId);
        int options = pollOptions(s);
        if (options == 0) throw ApiException.bad("NO_POLL", "This story has no poll.");
        if (choice == null || choice < 0 || choice >= options) throw ApiException.bad("CHOICE_INVALID", "Pick one of the answers.");
        StoryView v = viewOf(storyId, userId);
        v.setPollChoice(choice);
        v.setVotedAt(Instant.now());
        views.save(v);
        return Map.of("myVote", choice, "poll", pollResults(s, views.findByStoryId(storyId)));
    }

    // ------------------------------------------------------------------ the Jhamgat account (admin panel)

    /** A story from the official Jhamgat account for everyone with Stories. It can stay up longer than a day. */
    @Transactional
    public Story createOfficial(Long officialId, StoredFile file, int hours, String caption) {
        boolean video = file.getPurpose() == StoredFile.Purpose.STORY_VIDEO;
        if (!video && file.getPurpose() != StoredFile.Purpose.STORY_IMAGE) throw ApiException.bad("MEDIA_INVALID", "Add a photo or video.");
        Instant now = Instant.now();
        Story s = new Story();
        s.setAuthorId(officialId);
        s.setMediaType(video ? VIDEO : PHOTO);
        s.setFileId(file.getId());
        s.setDurationMs(video ? MAX_VIDEO_MS : 6000);
        s.setStyle(video ? "{\"f\":\"original\"}" : null);
        s.setCaption(trim(caption, 300));
        s.setAudience(PUBLIC);
        // Nobody can message the Jhamgat account, so no replies or reactions.
        s.setAllowReplies(false);
        s.setCreatedAt(now);
        s.setExpiresAt(now.plus(Duration.ofHours(Math.max(1, Math.min(hours, 24 * 30)))));
        return stories.save(s);
    }

    public List<Story> liveOfficial(Long officialId) {
        return stories.findByAuthorIdAndDeletedAtIsNullAndExpiresAtAfterOrderByIdAsc(officialId, Instant.now());
    }

    @Transactional
    public void deleteOfficial(Long officialId, Long storyId) {
        delete(officialId, storyId);
    }

    // ------------------------------------------------------------------ close friends, mute

    @Transactional(readOnly = true)
    public Map<String, Object> closeFriendList(Long userId) {
        requireEnabled(userId);
        List<Long> ids = closeFriends.findByOwnerId(userId).stream().map(StoryCloseFriend::getFriendId).toList();
        return Map.of("ids", ids, "people", users.summaries(ids).values());
    }

    @Transactional
    public Map<String, Object> setCloseFriends(Long userId, List<Long> ids) {
        requireEnabled(userId);
        List<Long> keep = audienceOf(userId, ids);
        closeFriends.deleteByOwnerId(userId);
        closeFriends.flush();
        for (Long id : keep) {
            StoryCloseFriend f = new StoryCloseFriend();
            f.setOwnerId(userId);
            f.setFriendId(id);
            closeFriends.save(f);
        }
        return closeFriendList(userId);
    }

    @Transactional
    public Map<String, Object> mute(Long userId, Long otherId, boolean on) {
        requireEnabled(userId);
        Optional<StoryMute> m = mutes.findByUserIdAndMutedId(userId, otherId);
        if (on && m.isEmpty() && !otherId.equals(userId)) {
            StoryMute x = new StoryMute();
            x.setUserId(userId);
            x.setMutedId(otherId);
            mutes.save(x);
        } else if (!on) {
            m.ifPresent(mutes::delete);
        }
        return Map.of("muted", on);
    }

    // ------------------------------------------------------------------ chat

    /** What a chat message sent from a story shows: the story while it's up, "no longer available" after. */
    public Map<String, Object> chatCard(Long viewerId, Long storyId) {
        Story s = stories.findById(storyId).orElse(null);
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("id", storyId);
        boolean available = s != null && canView(viewerId, s) && s.getExpiresAt().isAfter(Instant.now());
        m.put("available", available);
        if (s != null) m.put("authorId", s.getAuthorId());
        if (available) {
            m.put("mediaType", s.getMediaType());
            m.put("fileId", s.getFileId());
            m.put("overlayFileId", s.getOverlayFileId());
        }
        return m;
    }

    private Long sendToAuthor(Long userId, Story s, String body) {
        Long gid = ((Number) groups.direct(userId, s.getAuthorId()).get("id")).longValue();
        Message msg = new Message();
        msg.setGroupId(gid);
        msg.setSenderId(userId);
        msg.setKind(Message.Kind.TEXT);
        msg.setBody(body);
        msg.setStoryId(s.getId());
        msg = messages.save(msg);
        signals.changed(gid);
        chat.notifyMessage(msg);
        return gid;
    }

    // ------------------------------------------------------------------ expiry

    /** Every 10 minutes: stories past 24 hours (or deleted) go, with their photos, videos and views. */
    @Scheduled(fixedDelay = 600_000, initialDelay = 60_000)
    @Transactional
    public void removeExpired() {
        List<Story> gone = stories.gone(Instant.now());
        for (Story s : gone) {
            for (Long fid : new Long[]{s.getFileId(), s.getOverlayFileId()}) {
                if (fid == null) continue;
                storedFiles.findById(fid).ifPresent(files::delete);
            }
            views.deleteByStoryId(s.getId());
            audiences.deleteByStoryId(s.getId());
            stories.delete(s);
        }
        if (!gone.isEmpty()) log.info("Removed {} expired stories", gone.size());
    }

    // ------------------------------------------------------------------ helpers

    private Story requireOthers(Long userId, Long storyId) {
        Story s = requireVisible(userId, storyId);
        if (s.getAuthorId().equals(userId)) throw ApiException.bad("OWN_STORY", "That's your own story.");
        if (!s.isAllowReplies()) throw ApiException.conflict("REPLIES_OFF", "Replies are turned off for this story.");
        return s;
    }

    private StoryView viewOf(Long storyId, Long userId) {
        return views.findByStoryIdAndUserId(storyId, userId).orElseGet(() -> {
            StoryView v = new StoryView();
            v.setStoryId(storyId);
            v.setUserId(userId);
            return views.saveAndFlush(v);
        });
    }

    private List<Map<String, Object>> render(Long userId, List<Story> list) {
        if (list.isEmpty()) return List.of();
        Map<Long, StoryView> mine = new HashMap<>();
        views.findByUserIdAndStoryIdIn(userId, list.stream().map(Story::getId).toList()).forEach(v -> mine.put(v.getStoryId(), v));
        Map<Long, UserSummary> authors = users.summaries(list.stream().map(Story::getAuthorId).toList());
        List<Map<String, Object>> out = new ArrayList<>();
        for (Story s : list) {
            boolean own = s.getAuthorId().equals(userId);
            StoryView v = mine.get(s.getId());
            Map<String, Object> m = new LinkedHashMap<>();
            m.put("id", s.getId());
            m.put("author", authors.get(s.getAuthorId()));
            m.put("mine", own);
            m.put("mediaType", s.getMediaType());
            m.put("fileId", s.getFileId());
            m.put("overlayFileId", s.getOverlayFileId());
            m.put("trimStartMs", s.getTrimStartMs());
            m.put("durationMs", s.getDurationMs());
            m.put("style", s.getStyle());
            m.put("caption", s.getCaption());
            m.put("stickers", s.getStickers());
            m.put("closeFriends", CLOSE.equals(s.getAudience()));
            m.put("allowReplies", s.isAllowReplies());
            m.put("createdAt", s.getCreatedAt());
            m.put("expiresAt", s.getExpiresAt());
            m.put("seen", own || v != null);
            m.put("myReaction", v == null ? null : v.getReaction());
            m.put("myVote", v == null ? null : v.getPollChoice());
            if (own) {
                m.put("audience", s.getAudience());
                m.put("viewCount", s.getViewCount());
            }
            // Poll results: the author always; others once they've answered.
            if (pollOptions(s) > 0 && (own || (v != null && v.getPollChoice() != null))) {
                m.put("poll", pollResults(s, views.findByStoryId(s.getId())));
            }
            out.add(m);
        }
        return out;
    }

    private Map<String, Object> pollResults(Story s, List<StoryView> list) {
        int n = pollOptions(s);
        if (n == 0) return null;
        int[] counts = new int[n];
        int total = 0;
        for (StoryView v : list) {
            if (v.getPollChoice() != null && v.getPollChoice() >= 0 && v.getPollChoice() < n) {
                counts[v.getPollChoice()]++;
                total++;
            }
        }
        List<Integer> c = new ArrayList<>();
        for (int x : counts) c.add(x);
        return Map.of("counts", c, "total", total);
    }

    /** How many answers the story's poll has (0 = no poll). */
    private int pollOptions(Story s) {
        if (s.getStickers() == null) return 0;
        try {
            for (JsonNode n : json.readTree(s.getStickers())) {
                if ("poll".equals(n.path("type").asText())) return n.path("options").size();
            }
        } catch (Exception ignored) {
            // Checked when the story was made.
        }
        return 0;
    }

    /** Stickers are a JSON list; at most one poll, with 2 to 4 short answers. */
    private String validStickers(String raw) {
        if (raw == null || raw.isBlank()) return null;
        if (raw.length() > 2000) throw ApiException.bad("STICKERS_INVALID", "Too many stickers.");
        try {
            JsonNode list = json.readTree(raw);
            if (!list.isArray()) throw ApiException.bad("STICKERS_INVALID", "Those stickers couldn't be read.");
            int polls = 0;
            for (JsonNode n : list) {
                if (!"poll".equals(n.path("type").asText())) continue;
                polls++;
                JsonNode opts = n.path("options");
                if (polls > 1 || !opts.isArray() || opts.size() < 2 || opts.size() > 4) {
                    throw ApiException.bad("POLL_INVALID", "A poll needs 2 to 4 answers.");
                }
                for (JsonNode o : opts) {
                    if (o.asText().isBlank() || o.asText().length() > 40) throw ApiException.bad("POLL_INVALID", "Keep each answer under 40 characters.");
                }
                if (n.path("question").asText().length() > 120) throw ApiException.bad("POLL_INVALID", "Keep the question under 120 characters.");
            }
            return list.isEmpty() ? null : json.writeValueAsString(list);
        } catch (ApiException e) {
            throw e;
        } catch (Exception e) {
            throw ApiException.bad("STICKERS_INVALID", "Those stickers couldn't be read.");
        }
    }

    /** The people a story is shared with: real, active accounts, never myself, minus anyone blocked either way. */
    private List<Long> audienceOf(Long userId, List<Long> ids) {
        if (ids == null || ids.isEmpty()) return List.of();
        if (ids.size() > MAX_AUDIENCE) throw ApiException.bad("TOO_MANY", "Too many people in one go.");
        Set<Long> wanted = new LinkedHashSet<>(ids);
        wanted.remove(userId);
        List<Long> out = new ArrayList<>();
        for (User u : userRepo.findAllById(wanted)) {
            if (u.getDeletedAt() != null || u.getSuspendedAt() != null || u.getDisplayName() == null || u.isOfficial()) continue;
            if (blockedEitherWay(userId, u.getId())) continue;
            out.add(u.getId());
        }
        return out;
    }

    private boolean blockedEitherWay(Long a, Long b) {
        return blocks.findByBlockerIdAndBlockedId(a, b).isPresent() || blocks.findByBlockerIdAndBlockedId(b, a).isPresent();
    }

    private static int clamp(Integer v, int min, int max, int dflt) {
        return v == null ? dflt : Math.max(min, Math.min(max, v));
    }

    private static String trim(String s, int max) {
        if (s == null || s.isBlank()) return null;
        String t = s.trim();
        return t.length() > max ? t.substring(0, max) : t;
    }
}
