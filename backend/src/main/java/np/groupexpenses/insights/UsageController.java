package np.groupexpenses.insights;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.common.Auth;
import np.groupexpenses.insights.InsightsEntities.ScreenVisit;
import np.groupexpenses.insights.InsightsEntities.ScreenVisitRepository;
import org.springframework.web.bind.annotation.*;

import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.regex.Pattern;

/**
 * The app reports which screens were open and for how long, in small batches, for the admin Insights page.
 * Only route patterns (like /groups/:id) are accepted: no ids, text or anything someone typed.
 */
@RestController
@RequestMapping("/api/me/usage")
@RequiredArgsConstructor
public class UsageController {
    private static final Pattern SCREEN = Pattern.compile("^/[a-z0-9/:_-]{0,78}$");
    private final ScreenVisitRepository visits;

    public record VisitIn(String k, String s, Instant at, Long ms, Boolean c) {}
    public record UsageIn(List<VisitIn> visits, Integer build) {}

    @PostMapping
    public Map<String, Object> report(@Auth Long userId, @RequestBody UsageIn in) {
        if (in == null || in.visits() == null) return Map.of("saved", 0);
        Instant now = Instant.now();
        List<ScreenVisit> out = new ArrayList<>();
        for (VisitIn v : in.visits()) {
            if (out.size() >= 200) break;
            if (v == null || v.s() == null || v.at() == null || v.k() == null || v.k().isBlank() || v.k().length() > 40) continue;
            if (!SCREEN.matcher(v.s()).matches()) continue;
            // Ignore clocks far off and anything older than two weeks (the app keeps a small queue while offline).
            if (v.at().isAfter(now.plus(Duration.ofHours(1))) || v.at().isBefore(now.minus(Duration.ofDays(14)))) continue;
            long ms = v.ms() == null ? 0 : Math.max(0, Math.min(v.ms(), Duration.ofHours(6).toMillis()));
            ScreenVisit sv = new ScreenVisit();
            sv.setUserId(userId);
            sv.setVisitKey(v.k());
            sv.setScreen(v.s());
            sv.setStartedAt(v.at());
            sv.setMillis(ms);
            sv.setClosedApp(Boolean.TRUE.equals(v.c()));
            sv.setAppBuild(in.build());
            out.add(sv);
        }
        visits.saveAll(out);
        return Map.of("saved", out.size());
    }
}
