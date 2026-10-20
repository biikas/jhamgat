package np.groupexpenses.admin;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.group.Group;
import np.groupexpenses.group.GroupRepository;
import np.groupexpenses.user.User;
import np.groupexpenses.user.UserRepository;
import org.springframework.stereotype.Service;

import java.util.*;
import java.util.function.Function;
import java.util.stream.Collectors;

/** Resolves ids to names for list screens in one query per page. */
@Service
@RequiredArgsConstructor
public class AdminLookups {
    private final UserRepository users;
    private final GroupRepository groups;

    public Map<Long, User> users(Collection<Long> ids) {
        Set<Long> clean = ids.stream().filter(Objects::nonNull).collect(Collectors.toSet());
        if (clean.isEmpty()) return Map.of();
        return users.findAllById(clean).stream().collect(Collectors.toMap(User::getId, Function.identity()));
    }

    public Map<Long, Group> groups(Collection<Long> ids) {
        Set<Long> clean = ids.stream().filter(Objects::nonNull).collect(Collectors.toSet());
        if (clean.isEmpty()) return Map.of();
        return groups.findAllById(clean).stream().collect(Collectors.toMap(Group::getId, Function.identity()));
    }

    @SafeVarargs
    public static <T> Set<Long> ids(Collection<T> items, Function<T, Long>... getters) {
        Set<Long> out = new HashSet<>();
        for (T t : items) for (Function<T, Long> g : getters) {
            Long id = g.apply(t);
            if (id != null) out.add(id);
        }
        return out;
    }
}
