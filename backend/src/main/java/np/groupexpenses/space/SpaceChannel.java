package np.groupexpenses.space;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;

import java.time.Instant;

/** A text channel or voice room in a space; groupId is the chat group that carries its messages and members. */
@Entity
@Table(name = "chat_space_channel")
@Getter @Setter @NoArgsConstructor
public class SpaceChannel {
    public static final String TEXT = "TEXT", VOICE = "VOICE";

    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;
    private Long spaceId;
    private Long groupId;
    private String name;
    private String kind = TEXT;
    private String topic;
    private int position;
    private Instant createdAt = Instant.now();
}
