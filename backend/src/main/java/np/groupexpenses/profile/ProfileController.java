package np.groupexpenses.profile;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.common.Auth;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.multipart.MultipartFile;

import java.util.List;
import java.util.Map;

@RestController
@RequestMapping("/api/me/receiving-profiles")
@RequiredArgsConstructor
public class ProfileController {
    private final ProfileService service;

    @GetMapping
    public List<Map<String, Object>> list(@Auth Long userId) { return service.list(userId); }

    @PostMapping("/decode")
    public Map<String, Object> decode(@Auth Long userId, @RequestParam("file") MultipartFile file) { return service.decode(userId, file); }

    @PostMapping
    public Map<String, Object> create(@Auth Long userId, @RequestBody ProfileService.ProfileInput in) { return service.create(userId, in); }

    @PutMapping("/{id}")
    public Map<String, Object> replace(@Auth Long userId, @PathVariable Long id, @RequestBody ProfileService.ProfileInput in) {
        return service.replace(userId, id, in);
    }

    @PostMapping("/{id}/default")
    public void makeDefault(@Auth Long userId, @PathVariable Long id) { service.makeDefault(userId, id); }

    @GetMapping("/{id}/usage")
    public Map<String, Object> usage(@Auth Long userId, @PathVariable Long id) { return service.usage(userId, id); }

    @DeleteMapping("/{id}")
    public void remove(@Auth Long userId, @PathVariable Long id) { service.remove(userId, id); }
}
