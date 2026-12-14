package np.groupexpenses.file;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;

import java.time.Instant;

@Entity
@Getter @Setter @NoArgsConstructor
public class StoredFile {
    public enum Purpose { RECEIPT, PROOF, QR, CHAT_IMAGE, CHAT_VIDEO, CHAT_VOICE, AVATAR, POST_IMAGE, POST_VIDEO, STORY_IMAGE, STORY_VIDEO }

    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;
    private Long ownerId;
    @Enumerated(EnumType.STRING)
    private Purpose purpose;
    private String contentType;
    private long sizeBytes;
    private String storageKey;
    private Instant createdAt = Instant.now();
}
