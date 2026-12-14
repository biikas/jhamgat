package np.groupexpenses.admin;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.explore.ExploreAssistant;
import np.groupexpenses.explore.ExploreEntities.ExploreQueryRepository;
import np.groupexpenses.explore.PlacesClient;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;

import java.time.*;
import java.util.Map;

/** Explore usage: how many questions, by how many people, and roughly what Claude costs. */
@Controller
@RequestMapping("/admin/explore")
@RequiredArgsConstructor
public class AdminExploreController {
    private final ExploreQueryRepository queries;
    private final ExploreAssistant assistant;
    private final PlacesClient places;

    @Value("${app.admin.zone:Asia/Kathmandu}")
    private String zone;
    /** US dollars per million tokens for the configured model (Claude Haiku 5.5 list price by default). */
    @Value("${app.explore.price-in:0.10}")
    private double priceIn;
    @Value("${app.explore.price-out:0.50}")
    private double priceOut;

    @GetMapping
    public String page(Model model) {
        ZoneId z = ZoneId.of(zone);
        Instant today = LocalDate.now(z).atStartOfDay(z).toInstant();
        Instant week = today.minus(Duration.ofDays(6));
        Instant month = today.minus(Duration.ofDays(29));
        model.addAttribute("aiOn", assistant.enabled());
        model.addAttribute("mapsOn", places.enabled());
        model.addAttribute("modelName", assistant.model());
        model.addAttribute("googleCalls", places.calls());
        model.addAttribute("googlePhotosToday", places.photosToday());
        model.addAttribute("periods", new Object[][]{period("Today", today), period("Last 7 days", week), period("Last 30 days", month)});
        model.addAttribute("recent", queries.findTop100ByOrderByIdDesc());
        return "admin/explore";
    }

    private Object[] period(String label, Instant since) {
        long in = queries.inputTokensSince(since), out = queries.outputTokensSince(since);
        double usd = in / 1e6 * priceIn + out / 1e6 * priceOut;
        return new Object[]{label, queries.countByCreatedAtAfter(since), queries.usersSince(since), in + out, String.format("$%.2f", usd)};
    }
}
