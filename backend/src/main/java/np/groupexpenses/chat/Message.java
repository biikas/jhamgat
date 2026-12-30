package np.groupexpenses.chat;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;

import java.time.Instant;

/**
 * A chat entry. PLAN and EXPENSE messages are cards pointing at the real record; deleting the
 * message never deletes the outing or expense. Payment proofs are never posted to chat.
 */
@Entity
@Table(indexes = {@Index(columnList = "groupId,id"), @Index(columnList = "outingId,id")})
@Getter @Setter @NoArgsConstructor
public class Message {
    public enum Kind { TEXT, IMAGE, PLAN, EXPENSE, SYSTEM, VIDEO, VOICE }

    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;
    private Long groupId;
    /** Null = general group chat; set = that outing's discussion (also shown in the group chat). */
    private Long outingId;
    private Long senderId;
    /** SYSTEM lines only: who did it, so they read "You …" instead of their own name. */
    private Long actorId;
    @Enumerated(EnumType.STRING)
    private Kind kind = Kind.TEXT;
    @Column(length = 4000)
    private String body;
    private Long refId;
    /** The photo, video or voice note (by kind). */
    private Long imageFileId;
    /** VIDEO and VOICE: length in seconds. */
    private Integer mediaSeconds;
    private Long replyToId;
    private String clientId;
    /** A Nepali sticker key (the app draws it); body holds a plain-text fallback for older apps. */
    private String sticker;
    /** A GIF: "noto/<codepoint>" from Jhamgat's library or a media.tenor.com URL; body is "GIF" for older apps. */
    @Column(length = 512)
    private String gif;
    /** People @mentioned, as comma-separated user ids. */
    @Column(length = 1000)
    private String mentionIds;
    /** Sent from a story (a reply or a reaction): the chat shows that story above it. */
    private Long storyId;
    /** A game started in this chat (Chess, Ludo, Callbreak): the chat shows its live card. */
    private Long gameId;
    /** A poll card: the body says "📊 Poll: …" for apps that don't know polls yet. */
    private Long pollId;
    /** A Premium chat effect (thunder, rain, lava...) that plays over the whole chat; body is a plain-text fallback. */
    @Column(length = 16)
    private String effect;
    /** A Premium nudge template key (momo, settle...); body holds its text. */
    @Column(length = 24)
    private String nudge;
    private boolean pinned;
    private Instant createdAt = Instant.now();
    private Instant editedAt;
    private Instant deletedAt;

    public java.util.Set<Long> mentions() {
        java.util.Set<Long> out = new java.util.LinkedHashSet<>();
        if (mentionIds == null || mentionIds.isBlank()) return out;
        for (String x : mentionIds.split(",")) if (!x.isBlank()) out.add(Long.valueOf(x.trim()));
        return out;
    }
}
