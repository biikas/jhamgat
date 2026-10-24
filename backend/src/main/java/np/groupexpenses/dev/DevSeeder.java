package np.groupexpenses.dev;

import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import np.groupexpenses.activity.ActivityService;
import np.groupexpenses.chat.ChatService;
import np.groupexpenses.chat.Message;
import np.groupexpenses.chat.MessageRepository;
import np.groupexpenses.expense.Expense;
import np.groupexpenses.expense.ExpenseRevision;
import np.groupexpenses.expense.ExpenseShare;
import np.groupexpenses.expense.Repos.ExpenseRepository;
import np.groupexpenses.expense.Repos.RevisionRepository;
import np.groupexpenses.expense.Repos.ShareRepository;
import np.groupexpenses.group.*;
import np.groupexpenses.outing.Outing;
import np.groupexpenses.outing.OutingRepository;
import np.groupexpenses.outing.Rsvp;
import np.groupexpenses.outing.RsvpRepository;
import np.groupexpenses.payment.ClaimEvent;
import np.groupexpenses.payment.PaymentClaim;
import np.groupexpenses.payment.PaymentRepos.ClaimEventRepository;
import np.groupexpenses.payment.PaymentRepos.ClaimRepository;
import np.groupexpenses.profile.ReceivingProfile;
import np.groupexpenses.profile.ReceivingProfileRepository;
import np.groupexpenses.user.User;
import np.groupexpenses.user.UserRepository;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import java.time.*;
import java.util.List;
import java.util.Map;

/**
 * Dev-only seed of the reference scenario (brief §17, snapshot 2):
 * Dinner NPR 3,200 paid by Bikash, split four ways; Asha 800 and Milan 300 confirmed; Riya 800 pending.
 * Sign in with +977 98000000 01–05; the OTP is returned in the response in the dev profile.
 */
@Slf4j
@Component
@ConditionalOnProperty(name = "app.dev.seed", havingValue = "true")
@RequiredArgsConstructor
public class DevSeeder implements ApplicationRunner {
    static final ZoneId NPT = ZoneId.of("Asia/Kathmandu");

    private final UserRepository users;
    private final GroupRepository groups;
    private final MembershipRepository memberships;
    private final InviteRepository invites;
    private final OutingRepository outings;
    private final RsvpRepository rsvps;
    private final ExpenseRepository expenses;
    private final ShareRepository shares;
    private final RevisionRepository revisions;
    private final ClaimRepository claims;
    private final ClaimEventRepository claimEvents;
    private final ReceivingProfileRepository profiles;
    private final MessageRepository messages;
    private final ChatService chat;
    private final ActivityService activity;
    private final JdbcTemplate jdbc;

    private Duration shift = Duration.ZERO;

    private Instant rec(Instant t) { return t.minus(shift); }

    @Override
    public void run(ApplicationArguments args) {
        // Only ever seeds an empty database, so restarting never duplicates or overwrites real data.
        if (users.countByOfficialFalse() == 0) seedAll(); // the Jhamgat account alone doesn't count
    }

    /** Empties every application table (never Flyway's history) and re-seeds. Works on H2 and MySQL. */
    public void reset() {
        boolean mysql = jdbc.execute((org.springframework.jdbc.core.ConnectionCallback<Boolean>) c ->
                c.getMetaData().getDatabaseProductName().toLowerCase().contains("mysql"));
        String schemaFilter = mysql ? "table_schema = DATABASE()" : "table_schema = 'public'";
        List<String> tables = jdbc.queryForList("SELECT table_name FROM information_schema.tables WHERE " + schemaFilter
                + " AND table_type = 'BASE TABLE' AND LOWER(table_name) <> 'flyway_schema_history'", String.class);
        if (mysql) {
            jdbc.execute("SET FOREIGN_KEY_CHECKS = 0");
            for (String t : tables) jdbc.execute("TRUNCATE TABLE `" + t + "`");
            jdbc.execute("SET FOREIGN_KEY_CHECKS = 1");
        } else {
            jdbc.execute("SET REFERENTIAL_INTEGRITY FALSE");
            for (String t : tables) jdbc.execute("TRUNCATE TABLE \"" + t + "\" RESTART IDENTITY");
            jdbc.execute("SET REFERENTIAL_INTEGRITY TRUE");
        }
        seedAll();
    }

    @Transactional
    public void seedAll() {
        Instant base = LocalDateTime.of(2026, 10, 10, 18, 0).atZone(NPT).toInstant();
        // The brief's outing is on 10 Oct. When seeding before that date, record timestamps (posted, reported,
        // confirmed) are shifted into the past so history reads in order and visibility rules behave as in production.
        Instant latestRecord = base.plus(Duration.ofHours(19));
        shift = latestRecord.isAfter(Instant.now()) ? Duration.between(Instant.now().minus(Duration.ofHours(2)), latestRecord) : Duration.ZERO;
        User bikash = user("+9779800000001", "Bikash Shah");
        User asha = user("+9779800000002", "Asha Rai");
        User milan = user("+9779800000003", "Milan Thapa");
        User riya = user("+9779800000004", "Riya Shrestha");
        user("+9779800000005", "Nisha Gurung"); // not in any group: use for the invited-member path

        Group g = new Group();
        g.setName("Friday Friends");
        g.setDescription("Movies, momos and the odd trip");
        g.setCreatedBy(bikash.getId());
        g.setCreatedAt(rec(base.minus(Duration.ofDays(30))));
        g = groups.save(g);
        Instant joined = rec(base.minus(Duration.ofDays(30)));
        member(g, bikash, Membership.Role.OWNER, joined);
        member(g, asha, Membership.Role.ADMIN, joined.plusSeconds(60));
        member(g, milan, Membership.Role.MEMBER, joined.plusSeconds(120));
        member(g, riya, Membership.Role.MEMBER, joined.plusSeconds(180));

        invite(g, bikash, "FRI-4829", Instant.now().plus(Duration.ofDays(7)), null);
        invite(g, bikash, "FRI-OLD1", Instant.now().minus(Duration.ofDays(1)), null);

        ReceivingProfile p = new ReceivingProfile();
        p.setUserId(bikash.getId());
        p.setProviderLabel("Sample Wallet");
        p.setRecipientName("Bikash Shah");
        p.setAccountIdentifier("98XXXXXX01 (sample)");
        p.setQrPayload("SAMPLE-NOT-PAYABLE|Sample Wallet|Bikash Shah");
        p.setDecodeStatus("DECODED");
        p.setDecodedName("Bikash Shah");
        p.setDefault(true);
        profiles.save(p);

        Outing o = new Outing();
        o.setGroupId(g.getId());
        o.setTitle("Saturday Movie & Dinner");
        o.setActivityType("MOVIE");
        o.setStartAt(base);
        o.setEndAt(base.plus(Duration.ofHours(5)));
        o.setLocation("Kathmandu");
        o.setBudgetPerPersonMinor(100000L);
        o.setOrganiserId(bikash.getId());
        o.setPinnedNote("6:30 show, meet at the ticket counter by 6:15. Dinner after.");
        o.setPinnedBy(bikash.getId());
        o.setStatus(Outing.Status.SETTLING);
        o.setCreatedAt(rec(base.minus(Duration.ofDays(5))));
        o = outings.save(o);
        for (User u : List.of(bikash, asha, milan, riya)) rsvp(o, u, Rsvp.Response.GOING);

        Message plan = chat.postCard(g.getId(), null, bikash.getId(), Message.Kind.PLAN, o.getId(), o.getTitle());
        backdate(plan, base.minus(Duration.ofDays(5)));
        backdate(text(g, o, asha, "I'm in. Can we do the 6:30 show?"), base.minus(Duration.ofDays(4)));
        backdate(text(g, o, bikash, "Booked. Dinner after, I'll pay and we split later."), base.minus(Duration.ofDays(4)).plusSeconds(600));

        Expense e = new Expense();
        e.setGroupId(g.getId());
        e.setOutingId(o.getId());
        e.setTitle("Dinner");
        e.setCategory("FOOD");
        e.setMerchant("Thamel House");
        e.setExpenseDate(LocalDate.of(2026, 10, 10));
        e.setTotalMinor(320000);
        e.setPayerId(bikash.getId());
        e.setAuthorId(bikash.getId());
        e.setClientRequestId("seed-dinner");
        e.setCreatedAt(rec(base.plus(Duration.ofMinutes(220))));
        e.setPostedAt(e.getCreatedAt());
        e = expenses.save(e);
        int pos = 0;
        for (User u : List.of(bikash, asha, milan, riya)) shares.save(new ExpenseShare(e.getId(), u.getId(), 80000, pos++));
        ExpenseRevision r = new ExpenseRevision();
        r.setExpenseId(e.getId());
        r.setVersionNo(1);
        r.setKind("CREATED");
        r.setTitle("Dinner");
        r.setTotalMinor(320000);
        r.setSplitMode("EQUAL");
        r.setSharesCsv(bikash.getId() + ":80000," + asha.getId() + ":80000," + milan.getId() + ":80000," + riya.getId() + ":80000");
        r.setActorId(bikash.getId());
        r.setCreatedAt(e.getCreatedAt());
        revisions.save(r);
        backdate(chat.postCard(g.getId(), o.getId(), bikash.getId(), Message.Kind.EXPENSE, e.getId(), "Dinner"), e.getCreatedAt());

        Instant day2 = rec(base.plus(Duration.ofHours(15)));
        claim(e, asha, bikash, 80000, PaymentClaim.Status.CONFIRMED, day2, p);
        claim(e, milan, bikash, 30000, PaymentClaim.Status.CONFIRMED, day2.plus(Duration.ofHours(2)), p);
        PaymentClaim pending = claim(e, riya, bikash, 80000, PaymentClaim.Status.AWAITING_CONFIRMATION, day2.plus(Duration.ofHours(3)), p);

        backdate(text(g, null, asha, "Great night, same next month?"), day2.plus(Duration.ofHours(4)).minus(Duration.ofMinutes(1)));

        activity.notify(bikash.getId(), "PAYMENTS", "CONFIRM_CLAIM", "Riya reported sending NPR 800 for Dinner",
                "Check your account before confirming.", g.getId(), riya.getId(), "CLAIM", pending.getId(), true);
        activity.notify(milan.getId(), "EXPENSES", "SHARE_DUE", "Review your NPR 800 share",
                "Dinner · paid by Bikash · Saturday Movie & Dinner", g.getId(), bikash.getId(), "EXPENSE", e.getId(), true);
        activity.notify(bikash.getId(), "PAYMENTS", "CLAIM_CONFIRMED", "You confirmed NPR 300 from Milan", "NPR 500 still left to pay",
                g.getId(), bikash.getId(), "EXPENSE", e.getId(), false);
        activity.notify(bikash.getId(), "PAYMENTS", "CLAIM_CONFIRMED", "You confirmed NPR 800 from Asha", "Asha's share is settled",
                g.getId(), bikash.getId(), "EXPENSE", e.getId(), false);
        activity.notify(asha.getId(), "PAYMENTS", "CLAIM_CONFIRMED", "NPR 800 confirmed received by Bikash", "Your share of Dinner is settled.",
                g.getId(), bikash.getId(), "EXPENSE", e.getId(), false);

        // A second, multi-day plan with open RSVPs.
        Outing trip = new Outing();
        trip.setGroupId(g.getId());
        trip.setTitle("Pokhara Weekend");
        trip.setActivityType("TRIP");
        trip.setStartAt(LocalDateTime.of(2026, 11, 6, 7, 0).atZone(NPT).toInstant());
        trip.setEndAt(LocalDateTime.of(2026, 11, 8, 18, 0).atZone(NPT).toInstant());
        trip.setLocation("Pokhara, Lakeside");
        trip.setBudgetPerPersonMinor(800000L);
        trip.setNotes("Tourist bus from Kalanki. Two nights by the lake.");
        trip.setOrganiserId(asha.getId());
        trip = outings.save(trip);
        rsvp(trip, asha, Rsvp.Response.GOING);
        rsvp(trip, bikash, Rsvp.Response.INVITED);
        rsvp(trip, milan, Rsvp.Response.MAYBE);
        rsvp(trip, riya, Rsvp.Response.INVITED);
        chat.postCard(g.getId(), null, asha.getId(), Message.Kind.PLAN, trip.getId(), trip.getTitle());
        for (User u : List.of(bikash, riya)) {
            activity.notify(u.getId(), "PLANS", "RSVP", "Are you going to Pokhara Weekend?", "Fri 6 Nov – Sun 8 Nov · Pokhara, Lakeside · planned by Asha",
                    g.getId(), asha.getId(), "OUTING", trip.getId(), true);
        }
        log.info("Seeded demo data: Friday Friends, Dinner NPR 3,200 (snapshot 2). Invite code FRI-4829.");
    }

    private User user(String phone, String name) {
        User u = new User();
        u.setPhone(phone);
        u.setDisplayName(name);
        u.setTermsAcceptedAt(Instant.now());
        return users.save(u);
    }

    private void member(Group g, User u, Membership.Role role, Instant joinedAt) {
        Membership m = new Membership();
        m.setGroupId(g.getId());
        m.setUserId(u.getId());
        m.setRole(role);
        m.setJoinedAt(joinedAt);
        memberships.save(m);
    }

    private void invite(Group g, User by, String code, Instant expires, Long outingId) {
        Invite i = new Invite();
        i.setGroupId(g.getId());
        i.setCode(code);
        i.setCreatedBy(by.getId());
        i.setExpiresAt(expires);
        i.setOutingId(outingId);
        invites.save(i);
    }

    private void rsvp(Outing o, User u, Rsvp.Response resp) {
        Rsvp r = new Rsvp();
        r.setOutingId(o.getId());
        r.setUserId(u.getId());
        r.setResponse(resp);
        rsvps.save(r);
    }

    private Message text(Group g, Outing o, User u, String body) {
        Message m = new Message();
        m.setGroupId(g.getId());
        m.setOutingId(o == null ? null : o.getId());
        m.setSenderId(u.getId());
        m.setBody(body);
        return messages.save(m);
    }

    private Message backdate(Message m, Instant at) {
        m.setCreatedAt(at.isAfter(Instant.now()) ? rec(at) : at);
        return messages.save(m);
    }

    private PaymentClaim claim(Expense e, User from, User to, long amount, PaymentClaim.Status status, Instant at, ReceivingProfile dest) {
        PaymentClaim c = new PaymentClaim();
        c.setExpenseId(e.getId());
        c.setGroupId(e.getGroupId());
        c.setSenderId(from.getId());
        c.setRecipientId(to.getId());
        c.setCreatedBy(from.getId());
        c.setAmountMinor(amount);
        c.setMethod("QR");
        c.setSentAt(at);
        c.setCreatedAt(at);
        c.setStatus(status);
        c.setDestinationProfileId(dest.getId());
        c.setDestinationSnapshot(dest.snapshot());
        c.setClientRequestId("seed-" + from.getId() + "-" + amount);
        if (status == PaymentClaim.Status.CONFIRMED) c.setConfirmedAt(at.plus(Duration.ofMinutes(40)));
        c = claims.save(c);
        ClaimEvent rep = new ClaimEvent(c.getId(), from.getId(), "REPORTED", null, amount);
        rep.setCreatedAt(at);
        claimEvents.save(rep);
        if (status == PaymentClaim.Status.CONFIRMED) {
            ClaimEvent conf = new ClaimEvent(c.getId(), to.getId(), "CONFIRMED", null, amount);
            conf.setCreatedAt(c.getConfirmedAt());
            claimEvents.save(conf);
        }
        return c;
    }

    @RestController
    @RequestMapping("/api/dev")
    @ConditionalOnProperty(name = "app.dev.seed", havingValue = "true")
    @RequiredArgsConstructor
    public static class DevController {
        private final DevSeeder seeder;

        /** Resets the demo to the reference snapshot. Dev profile only. */
        @PostMapping("/reset")
        public Map<String, Object> reset(jakarta.servlet.http.HttpServletRequest request) {
            // Never reachable from the network, even in dev: wiping data is a local-machine action only.
            String ip = request.getRemoteAddr();
            if (!("127.0.0.1".equals(ip) || "0:0:0:0:0:0:0:1".equals(ip) || "::1".equals(ip))) {
                throw np.groupexpenses.common.ApiException.forbidden("Reset is only available from the server machine.");
            }
            seeder.reset();
            return Map.of("reset", true);
        }
    }
}
