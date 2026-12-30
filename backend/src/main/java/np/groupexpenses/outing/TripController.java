package np.groupexpenses.outing;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.RequiredArgsConstructor;
import lombok.Setter;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.common.Auth;
import np.groupexpenses.group.GroupAccess;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;

import java.time.Instant;
import java.util.*;

/**
 * Trips: a plan's day-by-day schedule and shared packing list. Anyone in the plan's group can add, tick and remove
 * items, like a shared list on the fridge.
 */
@RestController
@RequestMapping("/api")
@RequiredArgsConstructor
public class TripController {
    private final OutingRepository outings;
    private final TripItemRepository items;
    private final GroupAccess access;

    @Entity
    @Table(name = "outing_item")
    @Getter
    @Setter
    public static class TripItem {
        @Id @GeneratedValue(strategy = GenerationType.IDENTITY) private Long id;
        private Long outingId;
        private String kind;
        private Integer dayNo;
        private String timeText;
        private String title;
        private boolean done;
        private Long doneBy;
        private Long assigneeId;
        private Long createdBy;
        private Instant createdAt = Instant.now();
    }

    public interface TripItemRepository extends JpaRepository<TripItem, Long> {
        List<TripItem> findByOutingIdOrderByIdAsc(Long outingId);
        long countByOutingId(Long outingId);
    }

    public record NewItem(String kind, Integer dayNo, String timeText, String title, Long assigneeId) {}
    public record NewItems(List<NewItem> items) {}
    public record Change(Boolean done, String title, String timeText, Integer dayNo, Long assigneeId, Boolean unassign) {}

    static final int MAX_ITEMS = 300;

    @GetMapping("/outings/{id}/items")
    public List<Map<String, Object>> list(@Auth Long me, @PathVariable Long id) {
        allowed(id, me);
        return items.findByOutingIdOrderByIdAsc(id).stream().map(TripController::view).toList();
    }

    @PostMapping("/outings/{id}/items")
    @Transactional
    public List<Map<String, Object>> add(@Auth Long me, @PathVariable Long id, @RequestBody NewItems body) {
        Outing o = allowed(id, me);
        if (body.items() == null || body.items().isEmpty()) throw ApiException.bad("EMPTY", "Nothing to add");
        if (items.countByOutingId(id) + body.items().size() > MAX_ITEMS) throw ApiException.bad("FULL", "This trip's lists are full");
        List<Map<String, Object>> out = new ArrayList<>();
        for (NewItem n : body.items().stream().limit(60).toList()) {
            String kind = "PACK".equals(n.kind()) ? "PACK" : "PLAN";
            String title = n.title() == null ? "" : n.title().strip();
            if (title.isEmpty()) continue;
            TripItem t = new TripItem();
            t.setOutingId(o.getId());
            t.setKind(kind);
            t.setTitle(cut(title, 200));
            t.setTimeText(kind.equals("PLAN") ? blank(cut(n.timeText(), 16)) : null);
            t.setDayNo(kind.equals("PLAN") ? Math.max(1, Math.min(60, n.dayNo() == null ? 1 : n.dayNo())) : null);
            if (n.assigneeId() != null && access.isActive(o.getGroupId(), n.assigneeId())) t.setAssigneeId(n.assigneeId());
            t.setCreatedBy(me);
            out.add(view(items.save(t)));
        }
        return out;
    }

    @PatchMapping("/trip-items/{itemId}")
    @Transactional
    public Map<String, Object> change(@Auth Long me, @PathVariable Long itemId, @RequestBody Change c) {
        TripItem t = items.findById(itemId).orElseThrow(() -> ApiException.notFound("Item"));
        Outing o = allowed(t.getOutingId(), me);
        if (c.done() != null) {
            t.setDone(c.done());
            t.setDoneBy(c.done() ? me : null);
        }
        if (c.title() != null && !c.title().isBlank()) t.setTitle(cut(c.title().strip(), 200));
        if (c.timeText() != null) t.setTimeText(blank(cut(c.timeText(), 16)));
        if (c.dayNo() != null && "PLAN".equals(t.getKind())) t.setDayNo(Math.max(1, Math.min(60, c.dayNo())));
        if (Boolean.TRUE.equals(c.unassign())) t.setAssigneeId(null);
        else if (c.assigneeId() != null && access.isActive(o.getGroupId(), c.assigneeId())) t.setAssigneeId(c.assigneeId());
        return view(t);
    }

    @DeleteMapping("/trip-items/{itemId}")
    @Transactional
    public Map<String, Object> remove(@Auth Long me, @PathVariable Long itemId) {
        TripItem t = items.findById(itemId).orElseThrow(() -> ApiException.notFound("Item"));
        allowed(t.getOutingId(), me);
        items.delete(t);
        return Map.of("ok", true);
    }

    private Outing allowed(Long outingId, Long me) {
        Outing o = outings.findById(outingId).orElseThrow(() -> ApiException.notFound("Outing"));
        if (!access.isActive(o.getGroupId(), me)) throw ApiException.notFound("Outing");
        return o;
    }

    static Map<String, Object> view(TripItem t) {
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("id", t.getId());
        m.put("kind", t.getKind());
        m.put("dayNo", t.getDayNo());
        m.put("timeText", t.getTimeText());
        m.put("title", t.getTitle());
        m.put("done", t.isDone());
        m.put("doneBy", t.getDoneBy());
        m.put("assigneeId", t.getAssigneeId());
        m.put("createdBy", t.getCreatedBy());
        return m;
    }

    private static String cut(String s, int n) { return s == null ? null : s.length() <= n ? s : s.substring(0, n); }
    private static String blank(String s) { return s == null || s.isBlank() ? null : s.strip(); }
}
