package np.groupexpenses.story;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.common.Auth;
import org.springframework.web.bind.annotation.*;

import java.util.List;
import java.util.Map;

@RestController
@RequestMapping("/api/stories")
@RequiredArgsConstructor
public class StoryController {
    private final StoryService stories;

    public record ReactIn(String emoji) {}
    public record ReplyIn(String body) {}
    public record VoteIn(Integer choice) {}
    public record IdsIn(List<Long> ids) {}

    /** The story row on Home ({@code enabled: false} when stories aren't on for this account). */
    @GetMapping
    public Map<String, Object> tray(@Auth Long userId) { return stories.tray(userId); }

    @PostMapping
    public Map<String, Object> create(@Auth Long userId, @RequestBody StoryService.CreateIn in) { return stories.create(userId, in); }

    @DeleteMapping("/{id}")
    public void delete(@Auth Long userId, @PathVariable Long id) { stories.delete(userId, id); }

    @PostMapping("/{id}/view")
    public Map<String, Object> view(@Auth Long userId, @PathVariable Long id) { return stories.view(userId, id); }

    /** For the author: who viewed it and when. */
    @GetMapping("/{id}/viewers")
    public Map<String, Object> viewers(@Auth Long userId, @PathVariable Long id) { return stories.viewers(userId, id); }

    @PostMapping("/{id}/react")
    public Map<String, Object> react(@Auth Long userId, @PathVariable Long id, @RequestBody ReactIn in) { return stories.react(userId, id, in.emoji()); }

    @PostMapping("/{id}/reply")
    public Map<String, Object> reply(@Auth Long userId, @PathVariable Long id, @RequestBody ReplyIn in) { return stories.reply(userId, id, in.body()); }

    @PostMapping("/{id}/vote")
    public Map<String, Object> vote(@Auth Long userId, @PathVariable Long id, @RequestBody VoteIn in) { return stories.vote(userId, id, in.choice()); }

    @GetMapping("/close-friends")
    public Map<String, Object> closeFriends(@Auth Long userId) { return stories.closeFriendList(userId); }

    @PutMapping("/close-friends")
    public Map<String, Object> setCloseFriends(@Auth Long userId, @RequestBody IdsIn in) { return stories.setCloseFriends(userId, in.ids()); }

    @PostMapping("/mute/{otherId}")
    public Map<String, Object> mute(@Auth Long userId, @PathVariable Long otherId) { return stories.mute(userId, otherId, true); }

    @DeleteMapping("/mute/{otherId}")
    public Map<String, Object> unmute(@Auth Long userId, @PathVariable Long otherId) { return stories.mute(userId, otherId, false); }
}
