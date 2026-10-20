package np.groupexpenses.community;

import jakarta.persistence.EntityManager;
import lombok.RequiredArgsConstructor;
import np.groupexpenses.activity.ActivityService;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.community.CommunityEntities.*;
import static np.groupexpenses.community.CommunityEntities.GROUP;
import static np.groupexpenses.community.CommunityEntities.PUBLIC;
import np.groupexpenses.file.FileService;
import np.groupexpenses.file.StoredFile;
import np.groupexpenses.group.Group;
import np.groupexpenses.group.GroupAccess;
import np.groupexpenses.group.Membership;
import np.groupexpenses.group.MembershipRepository;
import np.groupexpenses.support.SupportEntities.Block;
import np.groupexpenses.support.SupportEntities.BlockRepository;
import np.groupexpenses.user.UserLookup;
import np.groupexpenses.user.UserSummary;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Duration;
import java.time.Instant;
import java.util.*;

/**
 * Who can see what: PUBLIC posts are visible to every signed-in user; GROUP posts only to active members of
 * that group. People you've blocked don't appear in your feed or comments. Moderated (hidden) posts are only
 * visible to their author.
 */
@Service
@RequiredArgsConstructor
public class CommunityService {
    public static final Set<String> TOPICS = Set.of("PLAN_IDEA", "FOOD", "TRIP", "MONEY_TIP", "QUESTION", "OTHER");
    static final int PAGE = 20;
    static final int MAX_POSTS_PER_HOUR = 10;
    static final int MAX_COMMENTS_PER_HOUR = 60;
    /** Supports notify the author at these counts only, so a popular post doesn't flood them. */
    static final Set<Integer> SUPPORT_MILESTONES = Set.of(1, 5, 10, 25, 50, 100, 250, 500, 1000);

    private final PostRepository posts;
    private final PostSupportRepository supports;
    private final PostCommentRepository comments;
    private final MembershipRepository memberships;
    private final GroupAccess groups;
    private final BlockRepository blocks;
    private final UserLookup users;
    private final FileService files;
    private final ActivityService activity;
    private final EntityManager em;

    public record PostIn(String body, String visibility, Long groupId, String topic, String place, Long imageFileId) {}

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
                where.append(" and p.hiddenAt is null and (p.visibility = 'PUBLIC'");
                if (!myGroups.isEmpty()) {
                    where.append(" or p.groupId in :gs");
                    params.put("gs", myGroups);
                }
                where.append(")");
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
        Set<Long> blocked = blockedBy(userId);
        List<PostComment> cs = comments.findByPostIdAndDeletedAtIsNullOrderByIdAsc(postId).stream()
                .filter(c -> c.getHiddenAt() == null && !blocked.contains(c.getAuthorId())).toList();
        Map<Long, UserSummary> authors = users.summaries(cs.stream().map(PostComment::getAuthorId).toList());
        m.put("comments", cs.stream().map(c -> {
            Map<String, Object> x = new LinkedHashMap<>();
            x.put("id", c.getId());
            x.put("body", c.getBody());
            x.put("createdAt", c.getCreatedAt());
            x.put("author", authors.get(c.getAuthorId()));
            x.put("mine", c.getAuthorId().equals(userId));
            x.put("canDelete", c.getAuthorId().equals(userId) || p.getAuthorId().equals(userId));
            return x;
        }).toList());
        return m;
    }

    /** Read access for a post image (FileController). */
    public boolean canViewImage(Long userId, Long fileId) {
        return posts.findByImageFileId(fileId).stream().anyMatch(p -> canView(userId, p));
    }

    // ------------------------------------------------------------------ writing

    @Transactional
    public Map<String, Object> create(Long userId, PostIn in) {
        String body = in.body() == null ? "" : in.body().trim();
        if (body.isEmpty() && in.imageFileId() == null) throw ApiException.bad("BODY_REQUIRED", "Write something or add a photo.");
        if (body.length() > 2000) throw ApiException.bad("TOO_LONG", "Keep it under 2,000 characters.");
        String topic = in.topic() == null || in.topic().isBlank() ? "OTHER" : in.topic().toUpperCase();
        if (!TOPICS.contains(topic)) throw ApiException.bad("TOPIC_INVALID", "Choose a topic.");
        String vis = in.visibility() == null ? PUBLIC : in.visibility().toUpperCase();
        Post p = new Post();
        if (GROUP.equals(vis)) {
            if (in.groupId() == null) throw ApiException.bad("GROUP_REQUIRED", "Choose which group can see this.");
            groups.requireActive(in.groupId(), userId);
            p.setGroupId(in.groupId());
        } else if (!PUBLIC.equals(vis)) {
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
        p.setPlace(in.place() == null || in.place().isBlank() ? null : in.place().trim().substring(0, Math.min(200, in.place().trim().length())));
        posts.save(p);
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

    @Transactional
    public Map<String, Object> comment(Long userId, Long postId, String text) {
        Post p = requireVisible(userId, postId);
        if (p.getHiddenAt() != null) throw ApiException.conflict("POST_HIDDEN", "This post was hidden by moderators, so it can't get new comments.");
        String body = text == null ? "" : text.trim();
        if (body.isEmpty()) throw ApiException.bad("BODY_REQUIRED", "Write a comment.");
        if (body.length() > 1000) throw ApiException.bad("TOO_LONG", "Keep comments under 1,000 characters.");
        if (comments.countByAuthorIdAndCreatedAtAfter(userId, Instant.now().minus(Duration.ofHours(1))) >= MAX_COMMENTS_PER_HOUR) {
            throw ApiException.conflict("TOO_MANY_COMMENTS", "You've commented a lot in the last hour. Try again a bit later.");
        }
        PostComment c = new PostComment();
        c.setPostId(postId);
        c.setAuthorId(userId);
        c.setBody(body);
        comments.save(c);
        posts.recountComments(postId);
        if (!p.getAuthorId().equals(userId) && !blockedBy(p.getAuthorId()).contains(userId)) {
            activity.notify(p.getAuthorId(), "COMMUNITY", "POST_COMMENT", users.get(userId).firstName() + " commented on your post",
                    "\"" + (body.length() > 80 ? body.substring(0, 80) + "…" : body) + "\"", p.getGroupId(), userId, "POST", p.getId(), false);
        }
        return detail(userId, postId);
    }

    @Transactional
    public void deleteComment(Long userId, Long commentId) {
        PostComment c = comments.findById(commentId).filter(x -> x.getDeletedAt() == null).orElseThrow(() -> ApiException.notFound("Comment"));
        Post p = posts.findById(c.getPostId()).orElseThrow();
        if (!c.getAuthorId().equals(userId) && !p.getAuthorId().equals(userId)) {
            throw ApiException.forbidden("You can delete your own comments, and comments on your own posts.");
        }
        c.setDeletedAt(Instant.now());
        comments.save(c);
        posts.recountComments(p.getId());
    }

    // ------------------------------------------------------------------ helpers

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
        return PUBLIC.equals(p.getVisibility()) || (p.getGroupId() != null && groups.isActive(p.getGroupId(), userId));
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
            m.put("supportCount", p.getSupportCount());
            m.put("commentCount", p.getCommentCount());
            m.put("supported", supported.contains(p.getId()));
            m.put("mine", p.getAuthorId().equals(userId));
            m.put("hidden", p.getHiddenAt() != null);
            m.put("createdAt", p.getCreatedAt());
            out.add(m);
        }
        return out;
    }
}
