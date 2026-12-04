package np.groupexpenses.community;

import jakarta.persistence.EntityManager;
import lombok.RequiredArgsConstructor;
import np.groupexpenses.activity.ActivityService;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.community.CommunityEntities.*;
import static np.groupexpenses.community.CommunityEntities.GROUP;
import static np.groupexpenses.community.CommunityEntities.PUBLIC;
import static np.groupexpenses.community.CommunityEntities.CONTACTS;
import static np.groupexpenses.community.CommunityEntities.SELECTED;
import np.groupexpenses.file.FileService;
import np.groupexpenses.file.StoredFile;
import np.groupexpenses.group.Group;
import np.groupexpenses.group.GroupAccess;
import np.groupexpenses.group.Membership;
import np.groupexpenses.group.MembershipRepository;
import np.groupexpenses.support.SupportEntities.Block;
import np.groupexpenses.support.SupportEntities.BlockRepository;
import np.groupexpenses.user.User;
import np.groupexpenses.user.UserLookup;
import np.groupexpenses.user.UserRepository;
import np.groupexpenses.user.UserSummary;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Duration;
import java.time.Instant;
import java.util.*;

/**
 * Who can see what: PUBLIC posts (the official Jhamgat account, and older posts) are visible to every signed-in
 * user; CONTACTS and SELECTED posts to the people on their audience list, picked from the author's phone contacts
 * when posting; legacy GROUP posts to active members of that group. People you've blocked don't appear in your
 * feed or comments. Moderated (hidden) posts are only visible to their author.
 */
@Service
@RequiredArgsConstructor
public class CommunityService {
    /** Facebook-style reactions on comments: Like, Love, Care, Haha, Wow, Sad, Angry. */
    public static final List<String> COMMENT_REACTIONS = List.of("👍", "❤️", "🥰", "😂", "😮", "😢", "😡");
    static final java.util.regex.Pattern STICKER = java.util.regex.Pattern.compile("[a-z0-9_]{1,32}");
    public static final Set<String> TOPICS = Set.of("PLAN_IDEA", "FOOD", "TRIP", "MONEY_TIP", "QUESTION", "OTHER");
    static final int PAGE = 20;
    static final int MAX_POSTS_PER_HOUR = 10;
    static final int MAX_COMMENTS_PER_HOUR = 60;
    static final int MAX_AUDIENCE = 3000;
    /** Supports notify the author at these counts only, so a popular post doesn't flood them. */
    static final Set<Integer> SUPPORT_MILESTONES = Set.of(1, 5, 10, 25, 50, 100, 250, 500, 1000);

    private final PostRepository posts;
    private final PostSupportRepository supports;
    private final PostCommentRepository comments;
    private final CommentReactionRepository commentReactions;
    private final PostAudienceRepository audiences;
    private final PostViewRepository views;
    private final UserRepository userRepo;
    private final MembershipRepository memberships;
    private final GroupAccess groups;
    private final BlockRepository blocks;
    private final UserLookup users;
    private final FileService files;
    private final ActivityService activity;
    private final EntityManager em;

    /** audienceIds: for CONTACTS, the author's contacts on Jhamgat; for SELECTED, the ones they picked. */
    public record PostIn(String body, String visibility, Long groupId, String topic, String place, Long imageFileId, List<Long> audienceIds) {}

    // ------------------------------------------------------------------ reading

    @Transactional(readOnly = true)
    public Map<String, Object> feed(Long userId, String scope, Long groupId, Long before) {
        List<Long> myGroups = myGroupIds(userId);
        Set<Long> blocked = blockedBy(userId);
        StringBuilder where = new StringBuilder("p.deletedAt is null");
        Map<String, Object> params = new HashMap<>();
        String s = scope == null ? "ALL" : scope.toUpperCase();
        if (groupId != null) {
            if (!myGroups.contains(groupId)) throw ApiException.notFound("Group");
            where.append(" and p.groupId = :g and p.hiddenAt is null");
            params.put("g", groupId);
        } else switch (s) {
            case "PUBLIC" -> where.append(" and p.visibility = 'PUBLIC' and p.hiddenAt is null");
            case "GROUPS" -> {
                if (myGroups.isEmpty()) return Map.of("posts", List.of(), "nextBefore", "");
                where.append(" and p.visibility = 'GROUP' and p.groupId in :gs and p.hiddenAt is null");
                params.put("gs", myGroups);
            }
            case "MINE" -> {
                where.append(" and p.authorId = :me");
                params.put("me", userId);
            }
            default -> {
                // The news feed: everyone's PUBLIC posts (the Jhamgat account), posts shared with me, my own, and
                // older group posts from my groups.
                where.append(" and (p.authorId = :me or (p.hiddenAt is null and (p.visibility = 'PUBLIC'"
                        + " or p.id in (select a.postId from PostAudience a where a.userId = :me)");
                params.put("me", userId);
                if (!myGroups.isEmpty()) {
                    where.append(" or (p.visibility = 'GROUP' and p.groupId in :gs)");
                    params.put("gs", myGroups);
                }
                where.append(")))");
            }
        }
        if (!blocked.isEmpty() && !"MINE".equals(s)) {
            where.append(" and p.authorId not in :blocked");
            params.put("blocked", blocked);
        }
        if (before != null) {
            where.append(" and p.id < :before");
            params.put("before", before);
        }
        var q = em.createQuery("select p from Post p where " + where + " order by p.id desc", Post.class).setMaxResults(PAGE);
        params.forEach(q::setParameter);
        List<Post> page = q.getResultList();
        List<Map<String, Object>> out = views(userId, page);
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("posts", out);
        m.put("nextBefore", page.size() == PAGE ? page.get(page.size() - 1).getId() : null);
        return m;
    }

    @Transactional(readOnly = true)
    public Map<String, Object> detail(Long userId, Long postId) {
        Post p = requireVisible(userId, postId);
        Map<String, Object> m = views(userId, List.of(p)).get(0);
        m.put("comments", commentThreads(userId, p));
        return m;
    }

    /** Read access for a post image (FileController). */
    public boolean canViewImage(Long userId, Long fileId) {
        return posts.findByImageFileId(fileId).stream().anyMatch(p -> canView(userId, p));
    }

    public boolean canViewVideo(Long userId, Long fileId) {
        return posts.findByVideoFileId(fileId).stream().anyMatch(p -> canView(userId, p));
    }

    // ------------------------------------------------------------------ writing

    @Transactional
    public Map<String, Object> create(Long userId, PostIn in) {
        String body = in.body() == null ? "" : in.body().trim();
        if (body.isEmpty() && in.imageFileId() == null) throw ApiException.bad("BODY_REQUIRED", "Write something or add a photo.");
        if (body.length() > 2000) throw ApiException.bad("TOO_LONG", "Keep it under 2,000 characters.");
        String topic = in.topic() == null || in.topic().isBlank() ? "OTHER" : in.topic().toUpperCase();
        if (!TOPICS.contains(topic)) topic = "OTHER";
        String vis = in.visibility() == null ? "" : in.visibility().toUpperCase();
        boolean official = users.isOfficial(userId);
        Post p = new Post();
        List<Long> audience = List.of();
        if (CONTACTS.equals(vis) || SELECTED.equals(vis)) {
            audience = audienceOf(userId, in.audienceIds());
            if (audience.isEmpty()) {
                throw ApiException.bad("AUDIENCE_EMPTY", SELECTED.equals(vis) ? "Choose at least one person to share with."
                        : "None of your contacts are on Jhamgat yet. Invite a few friends first.");
            }
        } else if (PUBLIC.equals(vis) && official) {
            // The Jhamgat account posts for everyone.
        } else if (GROUP.equals(vis) || PUBLIC.equals(vis)) {
            throw ApiException.bad("UPDATE_APP", "Update Jhamgat to post. Posts are now shared with your contacts.");
        } else {
            throw ApiException.bad("VISIBILITY_INVALID", "Choose who can see this.");
        }
        if (posts.countByAuthorIdAndCreatedAtAfter(userId, Instant.now().minus(Duration.ofHours(1))) >= MAX_POSTS_PER_HOUR) {
            throw ApiException.conflict("TOO_MANY_POSTS", "You've posted a lot in the last hour. Try again a bit later.");
        }
        if (in.imageFileId() != null) {
            StoredFile f = files.requireOwned(in.imageFileId(), userId, StoredFile.Purpose.POST_IMAGE);
            if (!f.getContentType().startsWith("image/")) throw ApiException.bad("NOT_AN_IMAGE", "Add a photo (JPG or PNG).");
            p.setImageFileId(f.getId());
        }
        p.setAuthorId(userId);
        p.setVisibility(vis);
        p.setTopic(topic);
        p.setBody(body.isEmpty() ? null : body);
        posts.save(p);
        for (Long id : audience) audiences.save(new PostAudience(p.getId(), id));
        return views(userId, List.of(p)).get(0);
    }

    @Transactional
    public void delete(Long userId, Long postId) {
        Post p = posts.findById(postId).filter(x -> x.getDeletedAt() == null).orElseThrow(() -> ApiException.notFound("Post"));
        if (!p.getAuthorId().equals(userId)) throw ApiException.forbidden("Only the person who posted this can delete it.");
        p.setDeletedAt(Instant.now());
        posts.save(p);
        activity.resolve("POST", postId, null);
    }

    @Transactional
    public Map<String, Object> support(Long userId, Long postId, boolean on) {
        Post p = requireVisible(userId, postId);
        Optional<PostSupport> existing = supports.findByPostIdAndUserId(postId, userId);
        if (on && existing.isEmpty()) {
            PostSupport s = new PostSupport();
            s.setPostId(postId);
            s.setUserId(userId);
            try {
                supports.saveAndFlush(s);
            } catch (DataIntegrityViolationException dup) {
                // Double tap: already supported.
            }
        } else if (!on) {
            existing.ifPresent(supports::delete);
            supports.flush();
        }
        posts.recountSupports(postId);
        p = posts.findById(postId).orElseThrow(); // fresh count after the recount
        if (on && existing.isEmpty() && !p.getAuthorId().equals(userId) && SUPPORT_MILESTONES.contains(p.getSupportCount())) {
            String who = users.get(userId).firstName();
            activity.notify(p.getAuthorId(), "COMMUNITY", "POST_SUPPORTED",
                    p.getSupportCount() == 1 ? who + " supports your post" : p.getSupportCount() + " people support your post",
                    excerpt(p), p.getGroupId(), userId, "POST", p.getId(), false);
        }
        return Map.of("supported", on, "supportCount", p.getSupportCount());
    }

    /** What a comment carries: text, and optionally one photo, GIF or sticker; a reply names its parent. */
    public record CommentIn(String body, Long parentId, Long imageFileId, String gif, String sticker) {}

    /**
     * Top-level comments, oldest first, each with its replies (oldest first). Hidden comments, and comments by
     * people the viewer blocked, are left out; so are replies whose top comment is gone.
     */
    private List<Map<String, Object>> commentThreads(Long userId, Post p) {
        Set<Long> blocked = blockedBy(userId);
        List<PostComment> cs = comments.findByPostIdAndDeletedAtIsNullOrderByIdAsc(p.getId()).stream()
                .filter(c -> c.getHiddenAt() == null && !blocked.contains(c.getAuthorId())).toList();
        Set<Long> ids = new HashSet<>();
        Set<Long> people = new HashSet<>();
        for (PostComment c : cs) {
            ids.add(c.getId());
            people.add(c.getAuthorId());
            if (c.getReplyToUserId() != null) people.add(c.getReplyToUserId());
        }
        Map<Long, UserSummary> who = users.summaries(people);
        Map<Long, List<CommentReaction>> rx = new HashMap<>();
        if (!ids.isEmpty()) commentReactions.findByCommentIdIn(ids).forEach(r -> rx.computeIfAbsent(r.getCommentId(), k -> new ArrayList<>()).add(r));
        Map<Long, List<Map<String, Object>>> replies = new LinkedHashMap<>();
        List<Map<String, Object>> top = new ArrayList<>();
        for (PostComment c : cs) {
            Map<String, Object> v = commentView(userId, p, c, who, rx.getOrDefault(c.getId(), List.of()));
            if (c.getParentId() == null) {
                v.put("replies", replies.computeIfAbsent(c.getId(), k -> new ArrayList<>()));
                top.add(v);
            } else if (ids.contains(c.getParentId())) {
                replies.computeIfAbsent(c.getParentId(), k -> new ArrayList<>()).add(v);
            }
        }
        return top;
    }

    private Map<String, Object> commentView(Long userId, Post p, PostComment c, Map<Long, UserSummary> who, List<CommentReaction> rx) {
        Map<String, Object> x = new LinkedHashMap<>();
        x.put("id", c.getId());
        x.put("parentId", c.getParentId());
        x.put("body", c.getBody());
        x.put("imageFileId", c.getImageFileId());
        x.put("gif", c.getGif());
        x.put("sticker", c.getSticker());
        x.put("createdAt", c.getCreatedAt());
        x.put("author", who.get(c.getAuthorId()));
        x.put("replyTo", c.getReplyToUserId() == null ? null : who.get(c.getReplyToUserId()));
        x.put("mine", c.getAuthorId().equals(userId));
        x.put("canDelete", c.getAuthorId().equals(userId) || p.getAuthorId().equals(userId));
        // Reactions: total, the most used first (up to 3), and the viewer's own.
        Map<String, Integer> counts = new HashMap<>();
        String mine = null;
        for (CommentReaction r : rx) {
            counts.merge(r.getEmoji(), 1, Integer::sum);
            if (r.getUserId().equals(userId)) mine = r.getEmoji();
        }
        List<String> topEmoji = counts.entrySet().stream()
                .sorted(Map.Entry.<String, Integer>comparingByValue().reversed()).limit(3).map(Map.Entry::getKey).toList();
        Map<String, Object> reactions = new LinkedHashMap<>();
        reactions.put("total", rx.size());
        reactions.put("top", topEmoji);
        reactions.put("mine", mine);
        x.put("reactions", reactions);
        return x;
    }

    @Transactional
    public Map<String, Object> comment(Long userId, Long postId, CommentIn in) {
        Post p = requireVisible(userId, postId);
        if (p.getHiddenAt() != null) throw ApiException.conflict("POST_HIDDEN", "This post was hidden by moderators, so it can't get new comments.");
        String body = in.body() == null ? "" : in.body().trim();
        String gif = in.gif() == null || in.gif().isBlank() ? null : in.gif().trim();
        String sticker = in.sticker() == null || in.sticker().isBlank() ? null : in.sticker().trim();
        int media = (in.imageFileId() != null ? 1 : 0) + (gif != null ? 1 : 0) + (sticker != null ? 1 : 0);
        if (media > 1) throw ApiException.bad("ONE_ATTACHMENT", "Add one photo, GIF or sticker per comment.");
        if (gif != null && !np.groupexpenses.chat.GifController.valid(gif)) throw ApiException.bad("GIF", "That GIF isn't available.");
        if (sticker != null && !STICKER.matcher(sticker).matches()) throw ApiException.bad("STICKER", "That sticker isn't available.");
        if (body.isEmpty() && media == 0) throw ApiException.bad("BODY_REQUIRED", "Write a comment.");
        if (body.length() > 1000) throw ApiException.bad("TOO_LONG", "Keep comments under 1,000 characters.");
        if (comments.countByAuthorIdAndCreatedAtAfter(userId, Instant.now().minus(Duration.ofHours(1))) >= MAX_COMMENTS_PER_HOUR) {
            throw ApiException.conflict("TOO_MANY_COMMENTS", "You've commented a lot in the last hour. Try again a bit later.");
        }
        // Replies are one level deep: answering a reply files it under the same top comment and names that person.
        PostComment parent = null;
        Long replyTo = null;
        if (in.parentId() != null) {
            PostComment target = comments.findById(in.parentId())
                    .filter(x -> x.getDeletedAt() == null && x.getPostId().equals(postId))
                    .orElseThrow(() -> ApiException.notFound("Comment"));
            parent = target.getParentId() == null ? target : comments.findById(target.getParentId()).orElse(target);
            if (target != parent && !target.getAuthorId().equals(userId)) replyTo = target.getAuthorId();
        }
        PostComment c = new PostComment();
        c.setPostId(postId);
        c.setAuthorId(userId);
        c.setBody(body.isEmpty() ? null : body);
        c.setParentId(parent == null ? null : parent.getId());
        c.setReplyToUserId(replyTo);
        if (in.imageFileId() != null) c.setImageFileId(files.requireOwned(in.imageFileId(), userId, StoredFile.Purpose.COMMENT_IMAGE).getId());
        c.setGif(gif);
        c.setSticker(sticker);
        comments.save(c);
        posts.recountComments(postId);

        String who = users.get(userId).firstName();
        String quote = body.isEmpty() ? (gif != null ? "GIF" : sticker != null ? "Sticker" : "Photo")
                : "\"" + (body.length() > 80 ? body.substring(0, 80) + "…" : body) + "\"";
        Set<Long> told = new HashSet<>();
        told.add(userId);
        // The person answered, then the top comment's author, then the post's author: each told once.
        if (replyTo != null && told.add(replyTo) && !blockedBy(replyTo).contains(userId)) {
            activity.notify(replyTo, "COMMUNITY", "POST_COMMENT", who + " replied to your comment", quote, p.getGroupId(), userId, "POST", p.getId(), false);
        }
        if (parent != null && told.add(parent.getAuthorId()) && !blockedBy(parent.getAuthorId()).contains(userId)) {
            activity.notify(parent.getAuthorId(), "COMMUNITY", "POST_COMMENT", who + " replied to your comment", quote, p.getGroupId(), userId, "POST", p.getId(), false);
        }
        if (told.add(p.getAuthorId()) && !blockedBy(p.getAuthorId()).contains(userId)) {
            activity.notify(p.getAuthorId(), "COMMUNITY", "POST_COMMENT", who + (parent == null ? " commented on your post" : " replied on your post"),
                    quote, p.getGroupId(), userId, "POST", p.getId(), false);
        }
        return detail(userId, postId);
    }

    /** Deleting a top comment removes its replies too, like Facebook. */
    @Transactional
    public void deleteComment(Long userId, Long commentId) {
        PostComment c = comments.findById(commentId).filter(x -> x.getDeletedAt() == null).orElseThrow(() -> ApiException.notFound("Comment"));
        Post p = posts.findById(c.getPostId()).orElseThrow();
        if (!c.getAuthorId().equals(userId) && !p.getAuthorId().equals(userId)) {
            throw ApiException.forbidden("You can delete your own comments, and comments on your own posts.");
        }
        Instant now = Instant.now();
        c.setDeletedAt(now);
        comments.save(c);
        if (c.getParentId() == null) {
            for (PostComment r : comments.findByParentIdAndDeletedAtIsNull(c.getId())) {
                r.setDeletedAt(now);
                comments.save(r);
            }
        }
        posts.recountComments(p.getId());
    }

    /** Sets, changes or (with the same emoji, or none) removes the viewer's reaction on a comment. */
    @Transactional
    public Map<String, Object> reactToComment(Long userId, Long commentId, String emoji) {
        PostComment c = comments.findById(commentId).filter(x -> x.getDeletedAt() == null && x.getHiddenAt() == null)
                .orElseThrow(() -> ApiException.notFound("Comment"));
        Post p = requireVisible(userId, c.getPostId());
        if (emoji != null && !emoji.isBlank() && !COMMENT_REACTIONS.contains(emoji)) throw ApiException.bad("EMOJI", "That reaction isn't available.");
        Optional<CommentReaction> cur = commentReactions.findByCommentIdAndUserId(commentId, userId);
        boolean fresh = false;
        if (emoji == null || emoji.isBlank() || cur.map(r -> r.getEmoji().equals(emoji)).orElse(false)) {
            cur.ifPresent(commentReactions::delete);
        } else {
            CommentReaction r = cur.orElseGet(CommentReaction::new);
            fresh = r.getId() == null;
            r.setCommentId(commentId);
            r.setUserId(userId);
            r.setEmoji(emoji);
            commentReactions.save(r);
        }
        if (fresh && !c.getAuthorId().equals(userId) && !blockedBy(c.getAuthorId()).contains(userId)) {
            String body = c.getBody() == null ? "your comment" : "\"" + (c.getBody().length() > 60 ? c.getBody().substring(0, 60) + "…" : c.getBody()) + "\"";
            activity.notify(c.getAuthorId(), "COMMUNITY", "POST_COMMENT", users.get(userId).firstName() + " reacted " + emoji + " to your comment",
                    body, p.getGroupId(), userId, "POST", p.getId(), false);
        }
        Map<Long, UserSummary> who = users.summaries(List.of(c.getAuthorId()));
        return commentView(userId, p, c, who, commentReactions.findByCommentIdIn(List.of(commentId)));
    }

    /** Who reacted to a comment, the viewer first, then newest first. */
    @Transactional(readOnly = true)
    public List<Map<String, Object>> commentReactors(Long userId, Long commentId) {
        PostComment c = comments.findById(commentId).filter(x -> x.getDeletedAt() == null).orElseThrow(() -> ApiException.notFound("Comment"));
        requireVisible(userId, c.getPostId());
        Set<Long> blocked = blockedBy(userId);
        List<CommentReaction> list = commentReactions.findByCommentIdOrderByIdDesc(commentId).stream()
                .filter(r -> !blocked.contains(r.getUserId())).toList();
        Map<Long, UserSummary> who = users.summaries(list.stream().map(CommentReaction::getUserId).toList());
        List<Map<String, Object>> out = new ArrayList<>();
        for (CommentReaction r : list) {
            if (!who.containsKey(r.getUserId())) continue;
            out.add(Map.of("emoji", r.getEmoji(), "user", who.get(r.getUserId()), "mine", r.getUserId().equals(userId)));
        }
        out.sort(Comparator.comparing(x -> !(Boolean) x.get("mine")));
        return out;
    }

    /** Read access for a comment photo (FileController): whoever can see the post. */
    public boolean canViewCommentImage(Long userId, Long fileId) {
        return comments.findByImageFileId(fileId).stream()
                .filter(c -> c.getDeletedAt() == null)
                .anyMatch(c -> posts.findById(c.getPostId()).map(p -> canView(userId, p)).orElse(false));
    }

    /** The app reports posts that were on screen; each person counts once per post, never the author. */
    @Transactional
    public Map<String, Object> recordViews(Long userId, List<Long> postIds) {
        if (postIds == null || postIds.isEmpty()) return Map.of("recorded", 0);
        Set<Long> ids = new LinkedHashSet<>(postIds.subList(0, Math.min(100, postIds.size())));
        Set<Long> seen = new HashSet<>(views.seenAmong(userId, ids));
        int n = 0;
        for (Long id : ids) {
            if (seen.contains(id)) continue;
            Post p = posts.findById(id).orElse(null);
            if (p == null || p.getAuthorId().equals(userId) || !canView(userId, p)) continue;
            PostView v = new PostView();
            v.setPostId(id);
            v.setUserId(userId);
            try {
                views.saveAndFlush(v);
            } catch (DataIntegrityViolationException dup) {
                continue; // counted by a parallel request
            }
            posts.recountViews(id);
            n++;
        }
        return Map.of("recorded", n);
    }

    /** Post insights for its author: who supported it, and how many people saw it. */
    @Transactional(readOnly = true)
    public Map<String, Object> insights(Long userId, Long postId) {
        Post p = posts.findById(postId).filter(x -> x.getDeletedAt() == null).orElseThrow(() -> ApiException.notFound("Post"));
        if (!p.getAuthorId().equals(userId)) throw ApiException.notFound("Post");
        List<PostSupport> list = supports.findByPostIdOrderByIdDesc(postId);
        Map<Long, UserSummary> who = users.summaries(list.stream().map(PostSupport::getUserId).toList());
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("viewCount", p.getViewCount());
        m.put("supportCount", p.getSupportCount());
        m.put("commentCount", p.getCommentCount());
        m.put("audienceCount", PUBLIC.equals(p.getVisibility()) ? null : audiences.countByPostId(postId));
        m.put("supporters", list.stream().map(s -> Map.of("user", who.get(s.getUserId()), "at", s.getCreatedAt())).toList());
        return m;
    }

    /** A post by the official Jhamgat account, for everyone (admin panel). */
    @Transactional
    public Post createOfficial(String body, Long imageFileId) { return createOfficial(body, imageFileId, null); }

    /** videoFileId: an MP4 for everyone's feed; the photo, if given, shows before it plays. */
    @Transactional
    public Post createOfficial(String body, Long imageFileId, Long videoFileId) {
        User official = officialAccount();
        String b = body == null ? "" : body.trim();
        if (b.isEmpty() && imageFileId == null && videoFileId == null) throw ApiException.bad("BODY_REQUIRED", "Write something or add a photo or video.");
        if (b.length() > 2000) throw ApiException.bad("TOO_LONG", "Keep it under 2,000 characters.");
        Post p = new Post();
        p.setAuthorId(official.getId());
        p.setVisibility(PUBLIC);
        p.setTopic("OTHER");
        p.setBody(b.isEmpty() ? null : b);
        p.setImageFileId(imageFileId);
        p.setVideoFileId(videoFileId);
        return posts.save(p);
    }

    /** The official Jhamgat account, created on first use. */
    @Transactional
    public User officialAccount() {
        return userRepo.findFirstByOfficialTrueOrderByIdAsc().orElseGet(() -> {
            User u = new User();
            u.setDisplayName("Jhamgat");
            u.setVerified(true);
            u.setOfficial(true);
            u.setTermsAcceptedAt(Instant.now());
            u.setNotifyPlans(false);
            u.setNotifyMessages(false);
            u.setNotifyExpenses(false);
            u.setNotifyPayments(false);
            u.setNotifyReminders(false);
            return userRepo.save(u);
        });
    }

    /** Does [viewer] see at least one post by [author]? Then they may see the author's profile photo. */
    public boolean seesPostsOf(Long viewer, Long author) {
        return posts.anyVisible(author, viewer);
    }

    // ------------------------------------------------------------------ helpers

    /** The people a post is shared with: real, active accounts, never myself, minus anyone blocked either way. */
    private List<Long> audienceOf(Long userId, List<Long> ids) {
        if (ids == null || ids.isEmpty()) return List.of();
        if (ids.size() > MAX_AUDIENCE) throw ApiException.bad("TOO_MANY", "Too many people in one go.");
        Set<Long> blocked = blockedBy(userId);
        Set<Long> wanted = new LinkedHashSet<>(ids);
        wanted.remove(userId);
        wanted.removeAll(blocked);
        List<Long> out = new ArrayList<>();
        for (User u : userRepo.findAllById(wanted)) {
            if (u.getDeletedAt() != null || u.getSuspendedAt() != null || u.getDisplayName() == null || u.isOfficial()) continue;
            if (blockedBy(u.getId()).contains(userId)) continue;
            out.add(u.getId());
        }
        return out;
    }

    private Post requireVisible(Long userId, Long postId) {
        Post p = posts.findById(postId).orElseThrow(() -> ApiException.notFound("Post"));
        if (!canView(userId, p)) throw ApiException.notFound("Post");
        return p;
    }

    boolean canView(Long userId, Post p) {
        if (p.getDeletedAt() != null) return false;
        if (p.getAuthorId().equals(userId)) return true;
        if (p.getHiddenAt() != null) return false;
        if (blockedBy(userId).contains(p.getAuthorId())) return false;
        return switch (p.getVisibility()) {
            case PUBLIC -> true;
            case CONTACTS, SELECTED -> audiences.existsByPostIdAndUserId(p.getId(), userId);
            default -> p.getGroupId() != null && groups.isActive(p.getGroupId(), userId);
        };
    }

    private List<Long> myGroupIds(Long userId) {
        return memberships.findByUserId(userId).stream().filter(Membership::isActive).map(Membership::getGroupId).toList();
    }

    private Set<Long> blockedBy(Long userId) {
        Set<Long> s = new HashSet<>();
        for (Block b : blocks.findByBlockerId(userId)) s.add(b.getBlockedId());
        return s;
    }

    private static String excerpt(Post p) {
        String b = p.getBody() == null ? (p.getPlace() == null ? "Photo" : p.getPlace()) : p.getBody();
        return b.length() > 80 ? b.substring(0, 80) + "…" : b;
    }

    private List<Map<String, Object>> views(Long userId, List<Post> list) {
        if (list.isEmpty()) return List.of();
        List<Long> ids = list.stream().map(Post::getId).toList();
        Set<Long> supported = new HashSet<>(supports.supportedAmong(userId, ids));
        Map<Long, UserSummary> authors = users.summaries(list.stream().map(Post::getAuthorId).toList());
        Map<Long, String> groupNames = new HashMap<>();
        for (Post p : list) {
            if (p.getGroupId() != null && !groupNames.containsKey(p.getGroupId())) {
                Group g = em.find(Group.class, p.getGroupId());
                groupNames.put(p.getGroupId(), g == null ? "Group" : g.getName());
            }
        }
        List<Map<String, Object>> out = new ArrayList<>();
        for (Post p : list) {
            Map<String, Object> m = new LinkedHashMap<>();
            m.put("id", p.getId());
            m.put("author", authors.get(p.getAuthorId()));
            m.put("visibility", p.getVisibility());
            m.put("groupId", p.getGroupId());
            m.put("groupName", p.getGroupId() == null ? null : groupNames.get(p.getGroupId()));
            m.put("topic", p.getTopic());
            m.put("body", p.getBody());
            m.put("place", p.getPlace());
            m.put("imageFileId", p.getImageFileId());
            m.put("videoFileId", p.getVideoFileId());
            m.put("supportCount", p.getSupportCount());
            m.put("commentCount", p.getCommentCount());
            // Only the author sees how many people saw a post; a video's views are shown to everyone.
            if (p.getAuthorId().equals(userId) || p.getVideoFileId() != null) m.put("viewCount", p.getViewCount());
            m.put("supported", supported.contains(p.getId()));
            m.put("mine", p.getAuthorId().equals(userId));
            m.put("hidden", p.getHiddenAt() != null);
            m.put("createdAt", p.getCreatedAt());
            out.add(m);
        }
        return out;
    }
}
