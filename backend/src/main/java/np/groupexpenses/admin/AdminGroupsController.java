package np.groupexpenses.admin;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.expense.Expense;
import np.groupexpenses.group.Group;
import np.groupexpenses.group.GroupRepository;
import np.groupexpenses.group.Membership;
import np.groupexpenses.group.MembershipRepository;
import np.groupexpenses.outing.Outing;
import np.groupexpenses.outing.OutingRepository;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.*;

import java.util.*;

/** Groups, their members, plans and bills. Read-only: admins never change group money or membership. */
@Controller
@RequestMapping("/admin/groups")
@RequiredArgsConstructor
public class AdminGroupsController {
    private final AdminQueries q;
    private final AdminLookups lookups;
    private final GroupRepository groups;
    private final MembershipRepository memberships;
    private final OutingRepository outings;

    @GetMapping
    public String list(@RequestParam(required = false) String q, @RequestParam(required = false) String status,
                       @RequestParam(defaultValue = "0") int page, Model model) {
        AdminQueries.Filter f = new AdminQueries.Filter();
        Long id = AdminQueries.asLong(q);
        if (id != null) f.and("g.id = :id", "id", id);
        else f.and("lower(g.name) like :q", "q", AdminQueries.like(q));
        if ("archived".equals(status)) f.and("g.archivedAt is not null");
        else if ("active".equals(status)) f.and("g.archivedAt is null");
        Paged<Group> p = this.q.page(Group.class, "g", "from Group g" + f.where(), "g.id desc", f.params(), page);
        List<Long> ids = p.items().stream().map(Group::getId).toList();
        model.addAttribute("page", p);
        model.addAttribute("memberCount", this.q.longMap(
                "select m.groupId, count(m) from Membership m where m.groupId in :ids and m.status = 'ACTIVE' group by m.groupId", ids));
        model.addAttribute("billCount", this.q.longMap(
                "select e.groupId, count(e) from Expense e where e.groupId in :ids group by e.groupId", ids));
        Map<Long, Long> value = new HashMap<>();
        if (!ids.isEmpty()) {
            for (Object[] r : this.q.rows("select e.groupId, sum(e.totalMinor) from Expense e where e.groupId in :ids and e.status in :s group by e.groupId",
                    Map.of("ids", ids, "s", AdminStatsService.LIVE))) value.put((Long) r[0], ((Number) r[1]).longValue());
        }
        model.addAttribute("billValue", value);
        model.addAttribute("users", lookups.users(AdminLookups.ids(p.items(), Group::getCreatedBy)));
        model.addAttribute("q", q);
        model.addAttribute("status", status);
        return "admin/groups";
    }

    @GetMapping("/{id}")
    public String detail(@PathVariable Long id, Model model) {
        Group g = groups.findById(id).orElseThrow(() -> new AdminNotFound("Group #" + id));
        List<Membership> ms = memberships.findByGroupId(id);
        ms.sort(Comparator.comparing((Membership m) -> m.getStatus().ordinal()).thenComparing(m -> m.getRole().ordinal()));
        List<Outing> plans = outings.findByGroupIdOrderByStartAtDesc(id);
        List<Expense> bills = q.list("select e from Expense e where e.groupId = :g order by e.id desc", Expense.class, Map.of("g", id), 100);
        Set<Long> userIds = new HashSet<>(AdminLookups.ids(ms, Membership::getUserId));
        userIds.addAll(AdminLookups.ids(bills, Expense::getPayerId));
        userIds.addAll(AdminLookups.ids(plans, Outing::getOrganiserId));
        if (g.getCreatedBy() != null) userIds.add(g.getCreatedBy());
        Map<String, Object> byGroup = Map.of("g", id);
        model.addAttribute("group", g);
        model.addAttribute("members", ms);
        model.addAttribute("plans", plans);
        model.addAttribute("bills", bills);
        model.addAttribute("users", lookups.users(userIds));
        model.addAttribute("planNames", plans.stream().collect(HashMap<Long, String>::new, (mm, o) -> mm.put(o.getId(), o.getTitle()), HashMap::putAll));
        model.addAttribute("totals", Map.of(
                "bills", q.count("select count(e) from Expense e where e.groupId = :g", byGroup),
                "value", q.count("select coalesce(sum(e.totalMinor), 0) from Expense e where e.groupId = :g and e.status in :s",
                        Map.of("g", id, "s", AdminStatsService.LIVE)),
                "confirmed", q.count("select coalesce(sum(c.amountMinor), 0) from PaymentClaim c where c.groupId = :g and c.status = 'CONFIRMED' and c.kind = 'PAYMENT'", byGroup),
                "messages", q.count("select count(m) from Message m where m.groupId = :g and m.kind <> 'SYSTEM'", byGroup),
                "invites", q.count("select count(i) from Invite i where i.groupId = :g and i.revokedAt is null", byGroup)));
        return "admin/group";
    }
}
