package np.groupexpenses.room;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.common.Auth;
import org.springframework.web.bind.annotation.*;

import java.util.List;
import java.util.Map;

@RestController
@RequestMapping("/api/rooms")
@RequiredArgsConstructor
public class RoomController {
    private final RoomService rooms;

    public record JoinIn(Boolean muted, Boolean video) {}
    public record SidIn(String sid) {}
    public record StateIn(String sid, Boolean muted, Boolean video, Boolean screen, Boolean deafened) {}
    public record SignalIn(String sid, Long to, String kind, String sdp) {}

    @GetMapping("/active")
    public List<Map<String, Object>> active(@Auth Long userId) { return rooms.active(userId); }

    @PostMapping("/{groupId}/join")
    public Map<String, Object> join(@Auth Long userId, @PathVariable Long groupId, @RequestBody(required = false) JoinIn in) {
        return rooms.join(userId, groupId, in != null && Boolean.TRUE.equals(in.muted()), in != null && Boolean.TRUE.equals(in.video()));
    }

    @PostMapping("/{groupId}/leave")
    public Map<String, Object> leave(@Auth Long userId, @PathVariable Long groupId, @RequestBody SidIn in) {
        return rooms.leave(userId, groupId, in.sid());
    }

    @PostMapping("/{groupId}/state")
    public Map<String, Object> state(@Auth Long userId, @PathVariable Long groupId, @RequestBody StateIn in) {
        return rooms.state(userId, groupId, in.sid(), in.muted(), in.video(), in.screen(), in.deafened());
    }

    @PostMapping("/{groupId}/signal")
    public Map<String, Object> signal(@Auth Long userId, @PathVariable Long groupId, @RequestBody SignalIn in) {
        return rooms.signal(userId, groupId, in.sid(), in.to(), in.kind(), in.sdp());
    }

    @GetMapping("/{groupId}/poll")
    public Map<String, Object> poll(@Auth Long userId, @PathVariable Long groupId, @RequestParam String sid,
                                    @RequestParam(defaultValue = "0") long since) throws InterruptedException {
        return rooms.poll(userId, groupId, sid, since);
    }
}
