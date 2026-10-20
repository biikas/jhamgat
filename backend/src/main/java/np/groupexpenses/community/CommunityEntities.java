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

/** Community: posts people share (outing ideas, spots, tips), supports and comments. No friends or follows. */
public final class CommunityEntities {
    private CommunityEntities() {}

    public static final String PUBLIC = "PUBLIC";
    public static final String GROUP = "GROUP";

    @Entity(name = "Post")
    @Table(name = "post")
    @Getter @Setter @NoArgsConstructor
    public static class Post {
        @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
        private Long id;
        private Long authorId;
        /** PUBLIC: every signed-in user. GROUP: active members of {@link #groupId} only. */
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
        private int supportCount;
        private int commentCount;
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
        @Column(length = 1000, nullable = false)
        private String body;
        @Column(nullable = false)
        private Instant createdAt = Instant.now();
        private Instant deletedAt;
        private Instant hiddenAt;
    }

    public interface PostRepository extends JpaRepository<Post, Long> {
        List<Post> findByImageFileId(Long fileId);

        long countByAuthorIdAndCreatedAtAfter(Long authorId, Instant after);

        @Modifying(flushAutomatically = true, clearAutomatically = true)
        @Query("update Post p set p.supportCount = (select count(s) from PostSupport s where s.postId = :id) where p.id = :id")
        void recountSupports(@Param("id") Long id);

        @Modifying(flushAutomatically = true, clearAutomatically = true)
        @Query("update Post p set p.commentCount = (select count(c) from PostComment c where c.postId = :id and c.deletedAt is null and c.hiddenAt is null) where p.id = :id")
        void recountComments(@Param("id") Long id);
    }

    public interface PostSupportRepository extends JpaRepository<PostSupport, Long> {
        Optional<PostSupport> findByPostIdAndUserId(Long postId, Long userId);

        @Query("select s.postId from PostSupport s where s.userId = :userId and s.postId in :postIds")
        List<Long> supportedAmong(@Param("userId") Long userId, @Param("postIds") Collection<Long> postIds);
    }

    public interface PostCommentRepository extends JpaRepository<PostComment, Long> {
        List<PostComment> findByPostIdAndDeletedAtIsNullOrderByIdAsc(Long postId);

        long countByAuthorIdAndCreatedAtAfter(Long authorId, Instant after);
    }
}
