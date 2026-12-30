package np.groupexpenses.group;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;

import java.time.Instant;

@Entity
@Table(name = "friend_group")
@Getter @Setter @NoArgsConstructor
public class Group {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;
    private String name;
    private String description;
    /** FRIENDS, TRIP, FLAT, WORK, OTHER */
    private String groupType = "FRIENDS";
    /** Launch supports NPR only; the column exists so we never silently net across currencies later. */
    private String currency = "NPR";
    private boolean requireApproval;
    private Long createdBy;
    private Instant createdAt = Instant.now();
    private Instant archivedAt;
    /** GROUP, or DIRECT for a one-to-one chat between two people (no invite link, no name of its own). */
    private String kind = "GROUP";
    /** For DIRECT chats: "smallerUserId:largerUserId", unique, so two people share exactly one chat. */
    private String directKey;
    /** Shared chat theme key (dashain, tihar, ...); null = classic. */
    private String theme;

    public boolean isDirect() { return "DIRECT".equals(kind); }
    /** A Spaces text channel or voice room: lives in Jhamgat Desktop's Spaces, not in the chat list. */
    public boolean isSpaceChannel() { return "CHANNEL".equals(kind) || "VOICE".equals(kind); }
}
