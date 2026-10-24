package np.groupexpenses.user;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.common.ApiException;
import org.springframework.stereotype.Component;

import java.util.*;

@Component
@RequiredArgsConstructor
public class UserLookup {
    private final UserRepository users;

    public User get(Long id) {
        return users.findById(id).orElseThrow(() -> ApiException.notFound("Person"));
    }

    public UserSummary summary(Long id) {
        return UserSummary.of(get(id));
    }

    public boolean isOfficial(Long id) {
        return users.findById(id).map(User::isOfficial).orElse(false);
    }

    public Map<Long, UserSummary> summaries(Collection<Long> ids) {
        Map<Long, UserSummary> m = new HashMap<>();
        users.findAllById(new HashSet<>(ids)).forEach(u -> m.put(u.getId(), UserSummary.of(u)));
        return m;
    }
}
