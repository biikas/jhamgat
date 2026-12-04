package np.groupexpenses.community;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.time.Instant;
import java.util.Collection;
import java.util.List;
import java.util.Optional;

/**
 * News feed: posts, supports, comments and views. People post for their contacts (CONTACTS) or chosen contacts
 * (SELECTED), like WhatsApp status; the official Jhamgat account posts for everyone (PUBLIC). GROUP is legacy.
 */
public final class CommunityEntities {
    private CommunityEntities() {}

    public static final String PUBLIC = "PUBLIC";
    public static final String GROUP = "GROUP";
    public static final String CONTACTS = "CONTACTS";
    public static final String SELECTED = "SELECTED";

    @Entity(name = "Post")
    @Table(name = "post")
    @Getter @Setter @NoArgsConstructor
    public static class Post {
        @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
        private Long id;
        private Long authorId;
        /** PUBLIC: everyone (official account). CONTACTS / SELECTED: the {@link PostAudience} list. GROUP: legacy, one group. */
        @Column(length = 10, nullable = false)
        private String visibility = PUBLIC;
        private Long groupId;
        /** PLAN_IDEA, FOOD, TRIP, MONEY_TIP, QUESTION, OTHER */
        @Column(length = 20, nullable = false)
        private String topic = "OTHER";
        @Column(length = 2000)
        private String body;
        @Column(length = 200)
        private String place;
        private Long imageFileId;
        /** Official Jhamgat posts only: an MP4 shown in the feed (the photo is its poster). */
        private Long videoFileId;
        private int supportCount;
        private int commentCount;
        private int viewCount;
        @Column(nullable = false)
        private Instant createdAt = Instant.now();
        private Instant deletedAt;
        /** Set by an admin (moderation). Only the author still sees it, marked hidden. */
        private Instant hiddenAt;
        @Column(length = 500)
        private String hiddenReason;
    }

    @Entity(name = "PostSupport")
    @Table(name = "post_support", uniqueConstraints = @UniqueConstraint(name = "uk_post_support_post_id_user_id", columnNames = {"postId", "userId"}))
    @Getter @Setter @NoArgsConstructor
    public static class PostSupport {
        @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
        private Long id;
        private Long postId;
        private Long userId;
        @Column(nullable = false)
        private Instant createdAt = Instant.now();
    }

    @Entity(name = "PostComment")
    @Table(name = "post_comment")
    @Getter @Setter @NoArgsConstructor
    public static class PostComment {
        @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
        private Long id;
        private Long postId;
        private Long authorId;
        @Column(length = 1000)
        private String body;
        @Column(nullable = false)
        private Instant createdAt = Instant.now();
        private Instant deletedAt;
        private Instant hiddenAt;
        /** The top-level comment this replies to (replies are one level deep, like Facebook). */
        private Long parentId;
        /** Whose comment was answered, when replying to a reply. */
        private Long replyToUserId;
        private Long imageFileId;
        @Column(length = 512)
        private String gif;
        @Column(length = 32)
        private String sticker;
    }

    @Entity(name = "CommentReaction")
    @Table(name = "comment_reaction", uniqueConstraints = @UniqueConstraint(name = "uk_comment_reaction_comment_id_user_id", columnNames = {"commentId", "userId"}))
    @Getter @Setter @NoArgsConstructor
    public static class CommentReaction {
        @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
        private Long id;
        private Long commentId;
        private Long userId;
        @Column(length = 16, nullable = false)
        private String emoji;
        @Column(nullable = false)
        private Instant createdAt = Instant.now();
    }

    @Entity(name = "PostAudience")
    @Table(name = "post_audience", uniqueConstraints = @UniqueConstraint(name = "uk_post_audience_post_id_user_id", columnNames = {"postId", "userId"}))
    @Getter @Setter @NoArgsConstructor
    public static class PostAudience {
        @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
        private Long id;
        private Long postId;
        private Long userId;

        public PostAudience(Long postId, Long userId) {
            this.postId = postId;
            this.userId = userId;
        }
    }

    @Entity(name = "PostView")
    @Table(name = "post_view", uniqueConstraints = @UniqueConstraint(name = "uk_post_view_post_id_user_id", columnNames = {"postId", "userId"}))
    @Getter @Setter @NoArgsConstructor
    public static class PostView {
        @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
        private Long id;
        private Long postId;
        private Long userId;
        @Column(nullable = false)
        private Instant createdAt = Instant.now();
    }

    public interface PostAudienceRepository extends JpaRepository<PostAudience, Long> {
        boolean existsByPostIdAndUserId(Long postId, Long userId);

        long countByPostId(Long postId);
    }

    public interface PostViewRepository extends JpaRepository<PostView, Long> {
        @Query("select v.postId from PostView v where v.userId = :userId and v.postId in :postIds")
        List<Long> seenAmong(@Param("userId") Long userId, @Param("postIds") Collection<Long> postIds);
    }

    public interface PostRepository extends JpaRepository<Post, Long> {
        List<Post> findByImageFileId(Long fileId);
        List<Post> findByVideoFileId(Long fileId);

        long countByAuthorIdAndCreatedAtAfter(Long authorId, Instant after);

        @Modifying(flushAutomatically = true, clearAutomatically = true)
        @Query("update Post p set p.supportCount = (select count(s) from PostSupport s where s.postId = :id) where p.id = :id")
        void recountSupports(@Param("id") Long id);

        @Modifying(flushAutomatically = true, clearAutomatically = true)
        @Query("update Post p set p.viewCount = (select count(v) from PostView v where v.postId = :id) where p.id = :id")
        void recountViews(@Param("id") Long id);

        /** Does [viewer] see any post by [author]? (Their profile photo is then visible too.) */
        @Query("select count(p) > 0 from Post p where p.authorId = :author and p.deletedAt is null and p.hiddenAt is null and "
                + "(p.visibility = 'PUBLIC' or p.id in (select a.postId from PostAudience a where a.userId = :viewer))")
        boolean anyVisible(@Param("author") Long author, @Param("viewer") Long viewer);

        @Modifying(flushAutomatically = true, clearAutomatically = true)
        @Query("update Post p set p.commentCount = (select count(c) from PostComment c where c.postId = :id and c.deletedAt is null and c.hiddenAt is null) where p.id = :id")
        void recountComments(@Param("id") Long id);
    }

    public interface PostSupportRepository extends JpaRepository<PostSupport, Long> {
        Optional<PostSupport> findByPostIdAndUserId(Long postId, Long userId);

        @Query("select s.postId from PostSupport s where s.userId = :userId and s.postId in :postIds")
        List<Long> supportedAmong(@Param("userId") Long userId, @Param("postIds") Collection<Long> postIds);

        List<PostSupport> findByPostIdOrderByIdDesc(Long postId);
    }

    public interface PostCommentRepository extends JpaRepository<PostComment, Long> {
        List<PostComment> findByPostIdAndDeletedAtIsNullOrderByIdAsc(Long postId);

        List<PostComment> findByParentIdAndDeletedAtIsNull(Long parentId);

        List<PostComment> findByImageFileId(Long imageFileId);

        long countByAuthorIdAndCreatedAtAfter(Long authorId, Instant after);
    }

    public interface CommentReactionRepository extends JpaRepository<CommentReaction, Long> {
        List<CommentReaction> findByCommentIdIn(Collection<Long> commentIds);

        List<CommentReaction> findByCommentIdOrderByIdDesc(Long commentId);

        Optional<CommentReaction> findByCommentIdAndUserId(Long commentId, Long userId);
    }
}
