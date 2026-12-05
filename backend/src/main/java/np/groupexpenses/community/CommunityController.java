package np.groupexpenses.community;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.common.Auth;
import org.springframework.web.bind.annotation.*;

import java.util.List;
import java.util.Map;

@RestController
@RequestMapping("/api")
@RequiredArgsConstructor
public class CommunityController {
    private final CommunityService community;

    public record CommentIn(String body, Long parentId) {}
    public record ViewsIn(List<Long> ids) {}

    /** scope: ALL (public + my groups), PUBLIC, GROUPS, MINE. Or groupId for one group. Paged with {@code before}. */
    @GetMapping("/feed")
    public Map<String, Object> feed(@Auth Long userId, @RequestParam(defaultValue = "ALL") String scope,
                                    @RequestParam(required = false) Long groupId, @RequestParam(required = false) Long before) {
        return community.feed(userId, scope, groupId, before);
    }

    @PostMapping("/posts")
    public Map<String, Object> create(@Auth Long userId, @RequestBody CommunityService.PostIn in) {
        return community.create(userId, in);
    }

    @GetMapping("/posts/{id}")
    public Map<String, Object> get(@Auth Long userId, @PathVariable Long id) {
        return community.detail(userId, id);
    }

    @DeleteMapping("/posts/{id}")
    public void delete(@Auth Long userId, @PathVariable Long id) {
        community.delete(userId, id);
    }

    /** Posts that were on screen in the feed. */
    @PostMapping("/posts/views")
    public Map<String, Object> views(@Auth Long userId, @RequestBody ViewsIn in) {
        return community.recordViews(userId, in.ids());
    }

    /** For the author: views, supports and who supported. */
    @GetMapping("/posts/{id}/insights")
    public Map<String, Object> insights(@Auth Long userId, @PathVariable Long id) {
        return community.insights(userId, id);
    }

    @PostMapping("/posts/{id}/support")
    public Map<String, Object> support(@Auth Long userId, @PathVariable Long id) {
        return community.support(userId, id, true);
    }

    @DeleteMapping("/posts/{id}/support")
    public Map<String, Object> unsupport(@Auth Long userId, @PathVariable Long id) {
        return community.support(userId, id, false);
    }

    @PostMapping("/posts/{id}/comments")
    public Map<String, Object> comment(@Auth Long userId, @PathVariable Long id, @RequestBody CommentIn in) {
        return community.comment(userId, id, in.body(), in.parentId());
    }

    @DeleteMapping("/comments/{id}")
    public void deleteComment(@Auth Long userId, @PathVariable Long id) {
        community.deleteComment(userId, id);
    }
}
