package np.groupexpenses.call;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.common.Auth;
import org.springframework.web.bind.annotation.*;

import java.util.List;
import java.util.Map;

@RestController
@RequestMapping("/api/calls")
@RequiredArgsConstructor
public class CallController {
    private final CallService service;

    public record StartIn(Long groupId, String offer) {}
    public record AnswerIn(String answer) {}

    @GetMapping("/ice")
    public Map<String, Object> ice(@Auth Long userId) { return service.iceServers(userId); }

    @PostMapping
    public Map<String, Object> start(@Auth Long userId, @RequestBody StartIn in) { return service.start(userId, in.groupId(), in.offer()); }

    /** The Calls tab: my calls, newest first. */
    @GetMapping
    public List<Map<String, Object>> history(@Auth Long userId) { return service.history(userId); }

    /** Clears my whole call log (the other people keep theirs). */
    @DeleteMapping
    public Map<String, Object> clear(@Auth Long userId) { return service.hide(userId, null); }

    @DeleteMapping("/{id}")
    public Map<String, Object> hide(@Auth Long userId, @PathVariable Long id) { return service.hide(userId, id); }

    @GetMapping("/incoming")
    public Map<String, Object> incoming(@Auth Long userId) { return service.incoming(userId); }

    @GetMapping("/{id}")
    public Map<String, Object> get(@Auth Long userId, @PathVariable Long id) { return service.get(userId, id); }

    @PostMapping("/{id}/answer")
    public Map<String, Object> answer(@Auth Long userId, @PathVariable Long id, @RequestBody AnswerIn in) { return service.answer(userId, id, in.answer()); }

    @PostMapping("/{id}/decline")
    public Map<String, Object> decline(@Auth Long userId, @PathVariable Long id) { return service.end(userId, id); }

    @PostMapping("/{id}/end")
    public Map<String, Object> end(@Auth Long userId, @PathVariable Long id) { return service.end(userId, id); }
}
