package np.groupexpenses.outing;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.common.Auth;
import org.springframework.http.MediaType;
import org.springframework.web.bind.annotation.*;

import java.util.List;
import java.util.Map;

@RestController
@RequestMapping("/api")
@RequiredArgsConstructor
public class OutingController {
    private final OutingService service;

    public record Response(String response) {}
    public record Reason(String reason) {}
    public record Archive(boolean acknowledgeOutstanding) {}
    public record Pin(String note) {}

    @GetMapping("/groups/{gid}/outings")
    public List<Map<String, Object>> list(@Auth Long userId, @PathVariable Long gid) { return service.list(userId, gid); }

    @PostMapping("/groups/{gid}/outings")
    public Map<String, Object> create(@Auth Long userId, @PathVariable Long gid, @RequestBody OutingService.OutingInput in) {
        return service.create(userId, gid, in);
    }

    @GetMapping("/outings/{id}")
    public Map<String, Object> detail(@Auth Long userId, @PathVariable Long id) { return service.detail(userId, id); }

    @PutMapping("/outings/{id}")
    public Map<String, Object> update(@Auth Long userId, @PathVariable Long id, @RequestBody OutingService.OutingInput in) {
        return service.update(userId, id, in);
    }

    @PostMapping("/outings/{id}/rsvp")
    public Map<String, Object> rsvp(@Auth Long userId, @PathVariable Long id, @RequestBody Response r) { return service.rsvp(userId, id, r.response()); }

    @PostMapping("/outings/{id}/cancel")
    public Map<String, Object> cancel(@Auth Long userId, @PathVariable Long id, @RequestBody Reason r) { return service.cancel(userId, id, r.reason()); }

    @PostMapping("/outings/{id}/archive")
    public Map<String, Object> archive(@Auth Long userId, @PathVariable Long id, @RequestBody Archive a) {
        return service.archive(userId, id, a.acknowledgeOutstanding());
    }

    @PostMapping("/outings/{id}/reopen")
    public Map<String, Object> reopen(@Auth Long userId, @PathVariable Long id) { return service.reopen(userId, id); }

    @PostMapping("/outings/{id}/pin")
    public Map<String, Object> pin(@Auth Long userId, @PathVariable Long id, @RequestBody Pin p) { return service.pin(userId, id, p.note()); }

    @PostMapping("/outings/{id}/repeat")
    public Map<String, Object> repeat(@Auth Long userId, @PathVariable Long id, @RequestBody OutingService.RepeatInput in) {
        return service.repeat(userId, id, in);
    }

    @GetMapping(value = "/outings/{id}/export", produces = MediaType.TEXT_PLAIN_VALUE)
    public String export(@Auth Long userId, @PathVariable Long id,
                         @RequestParam(defaultValue = "true") boolean includeNames,
                         @RequestParam(defaultValue = "false") boolean includeRepayments) {
        return service.export(userId, id, includeNames, includeRepayments);
    }
}
