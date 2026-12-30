package np.groupexpenses.space;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;

import java.time.Instant;

@Entity
@Table(name = "chat_space_member")
@Getter @Setter @NoArgsConstructor
public class SpaceMember {
    public enum Role { OWNER, ADMIN, MEMBER }

    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;
    private Long spaceId;
    private Long userId;
    @Enumerated(EnumType.STRING)
    private Role role = Role.MEMBER;
    private Instant joinedAt = Instant.now();

    public boolean canManage() { return role == Role.OWNER || role == Role.ADMIN; }
}
