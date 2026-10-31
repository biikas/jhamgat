package np.groupexpenses.story;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.time.Instant;
import java.util.Collection;
import java.util.List;
import java.util.Optional;

/** Stories: a photo or a short video for 24 hours, for contacts, chosen people or close friends. */
public final class StoryEntities {
    private StoryEntities() {}

    public static final String PHOTO = "PHOTO", VIDEO = "VIDEO";
    public static final String CONTACTS = "CONTACTS", SELECTED = "SELECTED", CLOSE = "CLOSE";
    /** The official Jhamgat account only: everyone who has Stories. */
    public static final String PUBLIC = "PUBLIC";

    @Entity(name = "Story")
    @Table(name = "story")
    @Getter @Setter @NoArgsConstructor
    public static class Story {
        @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
        private Long id;
        private Long authorId;
        @Column(length = 10, nullable = false)
        private String mediaType;
        private Long fileId;
        /** Videos: text, stickers and drawing as a transparent PNG over the video. */
        private Long overlayFileId;
        private int trimStartMs;
        private int durationMs = 5000;
        /** Videos: filter and adjustments, applied while playing. */
        @Column(length = 300)
        private String style;
        @Column(length = 300)
        private String caption;
        /** Interactive stickers as JSON (a poll). */
        @Column(length = 2000)
        private String stickers;
        /** CONTACTS, SELECTED or CLOSE (close friends); the people are in {@link StoryAudience}. */
        @Column(length = 12, nullable = false)
        private String audience;
        private boolean allowReplies = true;
        private int viewCount;
        @Column(nullable = false)
        private Instant createdAt = Instant.now();
        @Column(nullable = false)
        private Instant expiresAt;
        private Instant deletedAt;
    }

    @Entity(name = "StoryAudience")
    @Table(name = "story_audience", uniqueConstraints = @UniqueConstraint(name = "uk_story_audience_story_id_user_id", columnNames = {"storyId", "userId"}))
    @Getter @Setter @NoArgsConstructor
    public static class StoryAudience {
        @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
        private Long id;
        private Long storyId;
        private Long userId;

        public StoryAudience(Long storyId, Long userId) {
            this.storyId = storyId;
            this.userId = userId;
        }
    }

    @Entity(name = "StoryView")
    @Table(name = "story_view", uniqueConstraints = @UniqueConstraint(name = "uk_story_view_story_id_user_id", columnNames = {"storyId", "userId"}))
    @Getter @Setter @NoArgsConstructor
    public static class StoryView {
        @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
        private Long id;
        private Long storyId;
        private Long userId;
        @Column(nullable = false)
        private Instant createdAt = Instant.now();
        @Column(length = 16)
        private String reaction;
        private Instant reactedAt;
        private Integer pollChoice;
        private Instant votedAt;
    }

    @Entity(name = "StoryCloseFriend")
    @Table(name = "story_close_friend", uniqueConstraints = @UniqueConstraint(name = "uk_story_close_friend_owner_id_friend_id", columnNames = {"ownerId", "friendId"}))
    @Getter @Setter @NoArgsConstructor
    public static class StoryCloseFriend {
        @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
        private Long id;
        private Long ownerId;
        private Long friendId;
        @Column(nullable = false)
        private Instant createdAt = Instant.now();
    }

    @Entity(name = "StoryMute")
    @Table(name = "story_mute", uniqueConstraints = @UniqueConstraint(name = "uk_story_mute_user_id_muted_id", columnNames = {"userId", "mutedId"}))
    @Getter @Setter @NoArgsConstructor
    public static class StoryMute {
        @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
        private Long id;
        private Long userId;
        private Long mutedId;
        @Column(nullable = false)
        private Instant createdAt = Instant.now();
    }

    public interface StoryRepository extends JpaRepository<Story, Long> {
        @Query("select s from Story s where s.authorId = :author and s.deletedAt is null and s.expiresAt > :now order by s.id asc")
        List<Story> liveBy(@Param("author") Long author, @Param("now") Instant now);

        /** Live stories shared with [viewer] (and the Jhamgat account's stories for everyone), oldest first. */
        @Query("select s from Story s where s.deletedAt is null and s.expiresAt > :now and s.authorId <> :viewer and "
                + "(s.audience = 'PUBLIC' or s.id in (select a.storyId from StoryAudience a where a.userId = :viewer)) order by s.id asc")
        List<Story> liveFor(@Param("viewer") Long viewer, @Param("now") Instant now);

        @Query("select s from Story s where s.fileId = :f or s.overlayFileId = :f")
        List<Story> usingFile(@Param("f") Long fileId);

        /** Expired or deleted: their photos, videos and views are removed. */
        @Query("select s from Story s where s.expiresAt <= :now or s.deletedAt is not null")
        List<Story> gone(@Param("now") Instant now);

        long countByAuthorIdAndCreatedAtAfter(Long authorId, Instant after);

        List<Story> findByAuthorIdAndDeletedAtIsNullAndExpiresAtAfterOrderByIdAsc(Long authorId, Instant now);
    }

    public interface StoryAudienceRepository extends JpaRepository<StoryAudience, Long> {
        boolean existsByStoryIdAndUserId(Long storyId, Long userId);

        long countByStoryId(Long storyId);

        void deleteByStoryId(Long storyId);
    }

    public interface StoryViewRepository extends JpaRepository<StoryView, Long> {
        Optional<StoryView> findByStoryIdAndUserId(Long storyId, Long userId);

        List<StoryView> findByStoryIdOrderByCreatedAtDesc(Long storyId);

        List<StoryView> findByUserIdAndStoryIdIn(Long userId, Collection<Long> storyIds);

        List<StoryView> findByStoryId(Long storyId);

        void deleteByStoryId(Long storyId);
    }

    public interface StoryCloseFriendRepository extends JpaRepository<StoryCloseFriend, Long> {
        List<StoryCloseFriend> findByOwnerId(Long ownerId);

        boolean existsByOwnerIdAndFriendId(Long ownerId, Long friendId);

        void deleteByOwnerId(Long ownerId);
    }

    public interface StoryMuteRepository extends JpaRepository<StoryMute, Long> {
        List<StoryMute> findByUserId(Long userId);

        Optional<StoryMute> findByUserIdAndMutedId(Long userId, Long mutedId);
    }
}
