package np.groupexpenses.space;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.common.Auth;
import org.springframework.web.bind.annotation.*;

import java.util.List;
import java.util.Map;

@RestController
@RequestMapping("/api/spaces")
@RequiredArgsConstructor
public class SpaceController {
    private final SpaceService spaces;

    public record CodeIn(String code) {}
    public record PeopleIn(List<Long> userIds) {}
    public record RoleIn(String role) {}

    @GetMapping
    public List<Map<String, Object>> mine(@Auth Long userId) { return spaces.mine(userId); }

    @PostMapping
    public Map<String, Object> create(@Auth Long userId, @RequestBody SpaceService.SpaceIn in) { return spaces.create(userId, in); }

    @GetMapping("/invite/{code}")
    public Map<String, Object> preview(@Auth Long userId, @PathVariable String code) { return spaces.preview(userId, code); }

    @PostMapping("/join")
    public Map<String, Object> join(@Auth Long userId, @RequestBody CodeIn in) { return spaces.join(userId, in.code()); }

    @GetMapping("/{id}")
    public Map<String, Object> detail(@Auth Long userId, @PathVariable Long id) { return spaces.detail(userId, id); }

    @PatchMapping("/{id}")
    public Map<String, Object> update(@Auth Long userId, @PathVariable Long id, @RequestBody SpaceService.SpaceIn in) { return spaces.update(userId, id, in); }

    @DeleteMapping("/{id}")
    public Map<String, Object> delete(@Auth Long userId, @PathVariable Long id) { return spaces.delete(userId, id); }

    @PostMapping("/{id}/leave")
    public Map<String, Object> leave(@Auth Long userId, @PathVariable Long id) { return spaces.leave(userId, id); }

    @PostMapping("/{id}/members")
    public Map<String, Object> add(@Auth Long userId, @PathVariable Long id, @RequestBody PeopleIn in) { return spaces.addPeople(userId, id, in.userIds()); }

    @DeleteMapping("/{id}/members/{memberId}")
    public Map<String, Object> remove(@Auth Long userId, @PathVariable Long id, @PathVariable Long memberId) { return spaces.removeMember(userId, id, memberId); }

    @PostMapping("/{id}/members/{memberId}/role")
    public Map<String, Object> role(@Auth Long userId, @PathVariable Long id, @PathVariable Long memberId, @RequestBody RoleIn in) {
        return spaces.setRole(userId, id, memberId, in.role());
    }

    @PostMapping("/{id}/invite/reset")
    public Map<String, Object> reset(@Auth Long userId, @PathVariable Long id) { return spaces.resetInvite(userId, id); }

    @PostMapping("/{id}/channels")
    public Map<String, Object> createChannel(@Auth Long userId, @PathVariable Long id, @RequestBody SpaceService.ChannelIn in) {
        return spaces.createChannel(userId, id, in);
    }

    @PatchMapping("/{id}/channels/{channelId}")
    public Map<String, Object> updateChannel(@Auth Long userId, @PathVariable Long id, @PathVariable Long channelId, @RequestBody SpaceService.ChannelIn in) {
        return spaces.updateChannel(userId, id, channelId, in);
    }

    @DeleteMapping("/{id}/channels/{channelId}")
    public Map<String, Object> deleteChannel(@Auth Long userId, @PathVariable Long id, @PathVariable Long channelId) {
        return spaces.deleteChannel(userId, id, channelId);
    }
}
