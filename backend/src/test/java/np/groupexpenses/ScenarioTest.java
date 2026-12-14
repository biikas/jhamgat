package np.groupexpenses;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;

import java.util.UUID;

import static org.junit.jupiter.api.Assertions.*;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;

/** Walks the reference scenario (brief §17) through the HTTP API and checks every figure reconciles. */
@SpringBootTest(properties = "app.official.welcome=true")
@AutoConfigureMockMvc
@ActiveProfiles({"dev", "test"})
@org.junit.jupiter.api.TestMethodOrder(org.junit.jupiter.api.MethodOrderer.OrderAnnotation.class)
class ScenarioTest {
    @Autowired MockMvc mvc;
    @Autowired ObjectMapper json;
    @Autowired np.groupexpenses.sms.SmsLogRepository smsLog;

    static final java.util.Map<String, String> TOKENS = new java.util.HashMap<>();

    String login(String phone) throws Exception {
        if (TOKENS.containsKey(phone)) return TOKENS.get(phone);
        JsonNode otp = call(null, "POST", "/api/auth/otp/request", "{\"phone\":\"" + phone + "\"}", 200);
        JsonNode v = call(null, "POST", "/api/auth/otp/verify",
                "{\"phone\":\"" + phone + "\",\"code\":\"" + otp.get("devCode").asText() + "\"}", 200);
        TOKENS.put(phone, v.get("token").asText());
        return TOKENS.get(phone);
    }

    JsonNode confirm(String token, long claimId, int expect) throws Exception {
        long v = call(token, "GET", "/api/claims/" + claimId, null, 200).get("lockVersion").asLong();
        return call(token, "POST", "/api/claims/" + claimId + "/confirm", "{\"lockVersion\":" + v + "}", expect);
    }

    /** The first real group in someone's chat list (everyone also has a one-to-one chat with Jhamgat). */
    private long firstGroup(String token) throws Exception {
        for (JsonNode g : call(token, "GET", "/api/groups", null, 200)) if (!"DIRECT".equals(g.get("kind").asText())) return g.get("id").asLong();
        throw new AssertionError("No group");
    }

    JsonNode call(String token, String method, String path, String body, int expect) throws Exception {
        var req = switch (method) {
            case "GET" -> get(path);
            case "PUT" -> put(path);
            case "DELETE" -> delete(path);
            default -> post(path);
        };
        if (token != null) req.header("Authorization", "Bearer " + token);
        if (body != null) req.contentType(MediaType.APPLICATION_JSON).content(body);
        MvcResult r = mvc.perform(req).andReturn();
        String s = r.getResponse().getContentAsString();
        assertEquals(expect, r.getResponse().getStatus(), path + " → " + s);
        return s.isEmpty() ? null : json.readTree(s);
    }

    @Test
    @org.junit.jupiter.api.Order(1)
    void dinnerToSettlement() throws Exception {
        String bikash = login("9800000001");
        String milan = login("9800000003");
        String riya = login("9800000004");

        JsonNode home = call(bikash, "GET", "/api/home", null, 200);
        long dinnerId = home.get("attention").get(0).get("refType").asText().equals("CLAIM")
                ? call(bikash, "GET", "/api/claims/" + home.get("attention").get(0).get("refId").asLong(), null, 200).get("expense").get("id").asLong()
                : -1;
        // Snapshot 2: 1,100 confirmed, 1,300 outstanding including 800 pending.
        JsonNode e = call(bikash, "GET", "/api/expenses/" + dinnerId, null, 200);
        assertEquals(110000, e.get("payerSummary").get("confirmed").asLong());
        assertEquals(130000, e.get("payerSummary").get("outstanding").asLong());
        assertEquals(80000, e.get("payerSummary").get("pending").asLong());
        assertEquals(240000, e.get("payerSummary").get("recoverable").asLong());
        assertEquals(130000, home.get("owed").asLong());

        // Milan: 500 outstanding, all of it available.
        JsonNode m = call(milan, "GET", "/api/expenses/" + dinnerId, null, 200).get("me");
        assertEquals(50000, m.get("outstanding").asLong());
        assertEquals(50000, m.get("available").asLong());

        // Riya can't double-report: 800 is already reserved.
        JsonNode dup = call(riya, "POST", "/api/expenses/" + dinnerId + "/claims",
                "{\"clientRequestId\":\"" + UUID.randomUUID() + "\",\"amountMinor\":80000,\"method\":\"QR\"}", 409);
        assertEquals("ALREADY_REPORTED", dup.get("code").asText());

        // Bikash confirms Riya; second tap is idempotent.
        long riyaClaim = home.get("attention").get(0).get("refId").asLong();
        // A confirm that doesn't name the version the recipient saw is rejected.
        assertEquals("STALE", call(bikash, "POST", "/api/claims/" + riyaClaim + "/confirm", "{}", 409).get("code").asText());
        confirm(bikash, riyaClaim, 200);
        assertTrue(confirm(bikash, riyaClaim, 200).get("alreadyConfirmed").asBoolean());
        assertEquals(50000, call(bikash, "GET", "/api/expenses/" + dinnerId, null, 200).get("payerSummary").get("outstanding").asLong());

        // Milan reports 500 (retry with same request id doesn't duplicate), Bikash confirms.
        String rid = UUID.randomUUID().toString();
        JsonNode c1 = call(milan, "POST", "/api/expenses/" + dinnerId + "/claims", "{\"clientRequestId\":\"" + rid + "\",\"amountMinor\":50000,\"method\":\"QR\"}", 200);
        JsonNode c2 = call(milan, "POST", "/api/expenses/" + dinnerId + "/claims", "{\"clientRequestId\":\"" + rid + "\",\"amountMinor\":50000,\"method\":\"QR\"}", 200);
        assertEquals(c1.get("id").asLong(), c2.get("id").asLong());
        confirm(bikash, c1.get("id").asLong(), 200);

        JsonNode done = call(bikash, "GET", "/api/expenses/" + dinnerId, null, 200).get("payerSummary");
        assertEquals(240000, done.get("confirmed").asLong());
        assertEquals(0, done.get("outstanding").asLong());
        assertEquals(320000, done.get("total").asLong());

        // Outing summary: total stays 3,200 (not 5,600), all settled.
        long outingId = call(bikash, "GET", "/api/expenses/" + dinnerId, null, 200).get("outing").get("id").asLong();
        JsonNode summary = call(bikash, "GET", "/api/outings/" + outingId, null, 200).get("summary");
        assertEquals(320000, summary.get("totalSpent").asLong());
        assertEquals(80000, summary.get("myPersonalCost").asLong());
        assertEquals(240000, summary.get("repaidToMe").asLong());
        assertTrue(summary.get("allSettled").asBoolean());

        // Archive, then repeat with zero copied financial records.
        call(bikash, "POST", "/api/outings/" + outingId + "/archive", "{\"acknowledgeOutstanding\":false}", 200);
        JsonNode next = call(bikash, "POST", "/api/outings/" + outingId + "/repeat",
                "{\"title\":\"Saturday Movie & Dinner (Nov)\",\"startAt\":\"2026-11-14T12:15:00Z\",\"sameParticipants\":true}", 200);
        assertEquals(0, next.get("expenseCount").asInt());
        assertEquals(0, next.get("expenses").size());
    }

    @Test
    @org.junit.jupiter.api.Order(2)
    void exactSplitMustReconcileAndEqualSplitRoundsToFirst() throws Exception {
        String bikash = login("9800000001");
        long gid = firstGroup(bikash);
        JsonNode detail = call(bikash, "GET", "/api/groups/" + gid, null, 200);
        long a = detail.get("members").get(0).get("user").get("id").asLong();
        long b = detail.get("members").get(1).get("user").get("id").asLong();
        long c = detail.get("members").get(2).get("user").get("id").asLong();

        JsonNode mismatch = call(bikash, "POST", "/api/expenses", "{\"clientRequestId\":\"x1\",\"groupId\":" + gid
                + ",\"title\":\"Snacks\",\"totalMinor\":10000,\"splitMode\":\"EXACT\",\"shares\":[{\"userId\":" + a + ",\"amountMinor\":5000},{\"userId\":" + b + ",\"amountMinor\":4000}]}", 400);
        assertEquals("SPLIT_MISMATCH", mismatch.get("code").asText());
        assertEquals(1000, mismatch.get("details").get("difference").asLong());

        JsonNode created = call(bikash, "POST", "/api/expenses", "{\"clientRequestId\":\"x2\",\"groupId\":" + gid
                + ",\"title\":\"Snacks\",\"totalMinor\":10000,\"splitMode\":\"EQUAL\",\"shares\":[{\"userId\":" + a + "},{\"userId\":" + b + "},{\"userId\":" + c + "}]}", 200);
        JsonNode shares = call(bikash, "GET", "/api/expenses/" + created.get("expenseId").asLong(), null, 200).get("shares");
        assertEquals(3334, shares.get(0).get("amount").asLong());
        assertEquals(3333, shares.get(1).get("amount").asLong());
        assertEquals(3333, shares.get(2).get("amount").asLong());

        JsonNode dupWarn = call(bikash, "POST", "/api/expenses", "{\"clientRequestId\":\"x3\",\"groupId\":" + gid
                + ",\"title\":\"Snacks again\",\"totalMinor\":10000,\"shares\":[{\"userId\":" + a + "}]}", 409);
        assertEquals("POSSIBLE_DUPLICATE", dupWarn.get("code").asText());
    }

    @Test
    @org.junit.jupiter.api.Order(3)
    void reviewRegressions() throws Exception {
        String bikash = login("9800000001");
        String nisha = login("9800000005");
        long gid = firstGroup(bikash);
        JsonNode members = call(bikash, "GET", "/api/groups/" + gid, null, 200).get("members");
        long a = members.get(0).get("user").get("id").asLong(), b = members.get(1).get("user").get("id").asLong();

        // Long overflow in EXACT shares can't sneak past the total check.
        JsonNode overflow = call(bikash, "POST", "/api/expenses", "{\"clientRequestId\":\"ovf\",\"groupId\":" + gid + ",\"title\":\"x\",\"totalMinor\":100,"
                + "\"splitMode\":\"EXACT\",\"shares\":[{\"userId\":" + a + ",\"amountMinor\":9223372036854775807},{\"userId\":" + b + ",\"amountMinor\":102}]}", 400);
        assertEquals("SHARE_TOO_LARGE", overflow.get("code").asText());

        // Another group's outing chat and reply quotes aren't readable through your own group.
        long otherGroup = call(nisha, "POST", "/api/groups", "{\"name\":\"Nisha's crew\"}", 200).get("id").asLong();
        long otherOuting = call(nisha, "POST", "/api/groups/" + otherGroup + "/outings",
                "{\"title\":\"Secret plan\",\"startAt\":\"2026-12-01T10:00:00Z\"}", 200).get("id").asLong();
        call(bikash, "GET", "/api/groups/" + gid + "/messages?outingId=" + otherOuting, null, 404);
        long secret = call(nisha, "POST", "/api/groups/" + otherGroup + "/messages", "{\"body\":\"private\"}", 200).get("id").asLong();
        call(bikash, "POST", "/api/groups/" + gid + "/messages", "{\"body\":\"hi\",\"replyToId\":" + secret + "}", 404);
    }

    @Test
    @org.junit.jupiter.api.Order(4)
    void signInCodeIsFixedAndEverySmsIsLogged() throws Exception {
        long before = smsLog.count();
        call(null, "POST", "/api/auth/otp/request", "{\"phone\":\"9840000099\"}", 200);
        assertEquals(before + 1, smsLog.count());
        var row = smsLog.findAll().get((int) before);
        assertEquals("+9779840000099", row.getPhone());
        assertEquals("LOGGED", row.getStatus());
        assertTrue(row.getMessage().contains("123456"));
        // New number: account is created and needs profile setup.
        JsonNode v = call(null, "POST", "/api/auth/otp/verify", "{\"phone\":\"9840000099\",\"code\":\"123456\"}", 200);
        assertTrue(v.get("isNewUser").asBoolean());
        assertTrue(v.get("needsProfile").asBoolean());
    }

    @Test
    @org.junit.jupiter.api.Order(5)
    void profilePhotoLiveChangesAndOptionalPaymentMethod() throws Exception {
        String bikash = login("9800000001");
        String milan = login("9800000003");
        String stranger = login("9840000098");

        // Profile photo: upload, set, visible next to the name to group friends only.
        var file = new org.springframework.mock.web.MockMultipartFile("file", "me.png", "image/png", new byte[]{(byte) 0x89, 'P', 'N', 'G', 1, 2, 3});
        String up = mvc.perform(multipart("/api/files").file(file).param("purpose", "AVATAR").header("Authorization", "Bearer " + bikash))
                .andReturn().getResponse().getContentAsString();
        long fileId = json.readTree(up).get("id").asLong();
        JsonNode me = call(bikash, "PUT", "/api/me/avatar", "{\"fileId\":" + fileId + "}", 200);
        assertEquals(fileId, me.get("avatarFileId").asLong());
        long gid = firstGroup(bikash);
        boolean shown = false;
        for (JsonNode m : call(milan, "GET", "/api/groups/" + gid, null, 200).get("members")) {
            if (m.get("user").get("avatarFileId") != null && m.get("user").get("avatarFileId").asLong() == fileId) shown = true;
        }
        assertTrue(shown, "group members see the photo id");
        assertEquals(200, mvc.perform(get("/api/files/" + fileId).header("Authorization", "Bearer " + milan)).andReturn().getResponse().getStatus());
        assertEquals(404, mvc.perform(get("/api/files/" + fileId).header("Authorization", "Bearer " + stranger)).andReturn().getResponse().getStatus());
        // Someone else's file can't be used as your photo.
        call(milan, "PUT", "/api/me/avatar", "{\"fileId\":" + fileId + "}", 404);
        assertTrue(call(bikash, "DELETE", "/api/me/avatar", null, 200).get("avatarFileId").isNull());

        // Pulse: a new bill for Milan moves latestId on, so the app refreshes by itself.
        long before = call(milan, "GET", "/api/activity/pulse", null, 200).get("latestId").asLong();
        JsonNode detail = call(bikash, "GET", "/api/groups/" + gid, null, 200);
        long bikashId = call(bikash, "GET", "/api/me", null, 200).get("id").asLong();
        long milanId = call(milan, "GET", "/api/me", null, 200).get("id").asLong();
        long billId = call(bikash, "POST", "/api/expenses", "{\"clientRequestId\":\"pulse-1\",\"groupId\":" + gid
                + ",\"title\":\"Tea\",\"totalMinor\":20000,\"splitMode\":\"EQUAL\",\"shares\":[{\"userId\":" + bikashId + "},{\"userId\":" + milanId + "}]}", 200)
                .get("expenseId").asLong();
        JsonNode pulse = call(milan, "GET", "/api/activity/pulse", null, 200);
        assertTrue(pulse.get("latestId").asLong() > before);
        assertTrue(pulse.get("latest").get("title").asText().contains("100"), pulse.toString());
        assertTrue(detail.get("members").size() > 1);

        // "I've paid" with no method and no time: accepted, saved as OTHER, time defaults to now.
        JsonNode claim = call(milan, "POST", "/api/expenses/" + billId + "/claims",
                "{\"clientRequestId\":\"" + UUID.randomUUID() + "\",\"amountMinor\":10000}", 200);
        JsonNode c = call(milan, "GET", "/api/claims/" + claim.get("id").asLong(), null, 200);
        assertEquals("OTHER", c.get("method").asText());
        assertFalse(c.get("sentAt").isNull());
    }

    @Test
    @org.junit.jupiter.api.Order(6)
    void communityPostsSupportsCommentsAndVisibility() throws Exception {
        String bikash = login("9800000001");
        String milan = login("9800000003");
        String outsider = login("9800000005"); // Nisha: not in Friday Friends
        long gid = firstGroup(bikash);

        long milanId = call(milan, "GET", "/api/me", null, 200).get("id").asLong();
        long outsiderId = call(outsider, "GET", "/api/me", null, 200).get("id").asLong();
        // Posts go to the author's contacts (or chosen contacts), like WhatsApp status.
        long pub = call(bikash, "POST", "/api/posts", "{\"body\":\"Best momo in Thamel?\",\"visibility\":\"CONTACTS\",\"audienceIds\":["
                + milanId + "," + outsiderId + "]}", 200).get("id").asLong();
        long grp = call(bikash, "POST", "/api/posts", "{\"body\":\"Pokhara again in December?\",\"visibility\":\"SELECTED\",\"audienceIds\":["
                + milanId + "]}", 200).get("id").asLong();
        // Everyone-posts are only for the Jhamgat account; group posts are gone; an empty audience is refused.
        call(bikash, "POST", "/api/posts", "{\"body\":\"x\",\"visibility\":\"PUBLIC\"}", 400);
        call(outsider, "POST", "/api/posts", "{\"body\":\"x\",\"visibility\":\"GROUP\",\"groupId\":" + gid + "}", 400);
        call(bikash, "POST", "/api/posts", "{\"body\":\"x\",\"visibility\":\"SELECTED\",\"audienceIds\":[]}", 400);
        call(bikash, "POST", "/api/posts", "{\"body\":\"  \",\"visibility\":\"CONTACTS\",\"audienceIds\":[" + milanId + "]}", 400);

        // Visibility: the outsider was only in the contacts post; Milan sees both.
        String outFeed = call(outsider, "GET", "/api/feed", null, 200).toString();
        assertTrue(outFeed.contains("Best momo") && !outFeed.contains("Pokhara again"), outFeed);
        call(outsider, "GET", "/api/posts/" + grp, null, 404);
        String memberFeed = call(milan, "GET", "/api/feed", null, 200).toString();
        assertTrue(memberFeed.contains("Best momo") && memberFeed.contains("Pokhara again"));
        assertTrue(call(bikash, "GET", "/api/feed", null, 200).toString().contains("Pokhara again")); // my own posts too

        // Views: each person once, never the author, only posts they can see; only the author sees the count.
        call(milan, "POST", "/api/posts/views", "{\"ids\":[" + pub + "," + grp + "," + pub + "]}", 200);
        call(milan, "POST", "/api/posts/views", "{\"ids\":[" + pub + "]}", 200);
        call(outsider, "POST", "/api/posts/views", "{\"ids\":[" + pub + "," + grp + "]}", 200);
        call(bikash, "POST", "/api/posts/views", "{\"ids\":[" + pub + "]}", 200);
        assertEquals(2, call(bikash, "GET", "/api/posts/" + pub, null, 200).get("viewCount").asInt());
        assertEquals(1, call(bikash, "GET", "/api/posts/" + grp, null, 200).get("viewCount").asInt());
        assertTrue(call(milan, "GET", "/api/posts/" + pub, null, 200).get("viewCount") == null);

        // Support is a toggle and counts once per person, even on double taps.
        call(milan, "POST", "/api/posts/" + pub + "/support", null, 200);
        assertEquals(1, call(milan, "POST", "/api/posts/" + pub + "/support", null, 200).get("supportCount").asInt());
        assertEquals(2, call(outsider, "POST", "/api/posts/" + pub + "/support", null, 200).get("supportCount").asInt());
        assertEquals(1, call(outsider, "DELETE", "/api/posts/" + pub + "/support", null, 200).get("supportCount").asInt());
        assertTrue(call(milan, "GET", "/api/posts/" + pub, null, 200).get("supported").asBoolean());
        JsonNode insights = call(bikash, "GET", "/api/posts/" + pub + "/insights", null, 200);
        assertEquals(1, insights.get("supporters").size());
        assertEquals(2, insights.get("viewCount").asInt());
        call(milan, "GET", "/api/posts/" + pub + "/insights", null, 404);

        // Comments: visible to viewers, counted, and the author is notified.
        JsonNode d = call(outsider, "POST", "/api/posts/" + pub + "/comments", "{\"body\":\"Try the place near Chhetrapati\"}", 200);
        assertEquals(1, d.get("commentCount").asInt());
        assertTrue(call(bikash, "GET", "/api/activity", null, 200).toString().contains("commented on your post"));
        long commentId = d.get("comments").get(0).get("id").asLong();

        // Replies: attach to the comment, notify the person replied to, and a reply to a reply stays in the same thread.
        JsonNode r = call(bikash, "POST", "/api/posts/" + pub + "/comments", "{\"body\":\"Thanks, will try!\",\"parentId\":" + commentId + "}", 200);
        assertEquals(2, r.get("commentCount").asInt());
        long replyId = r.get("comments").get(1).get("id").asLong();
        assertEquals(commentId, r.get("comments").get(1).get("parentId").asLong());
        assertTrue(call(outsider, "GET", "/api/activity", null, 200).toString().contains("replied to your comment"));
        JsonNode r2 = call(outsider, "POST", "/api/posts/" + pub + "/comments", "{\"body\":\"Go early\",\"parentId\":" + replyId + "}", 200);
        assertEquals(commentId, r2.get("comments").get(2).get("parentId").asLong());
        assertTrue(call(bikash, "GET", "/api/activity", null, 200).toString().contains("replied to your comment"));
        call(milan, "POST", "/api/posts/" + pub + "/comments", "{\"body\":\"x\",\"parentId\":999999}", 404);
        call(bikash, "DELETE", "/api/comments/" + replyId, null, 200);
        call(outsider, "DELETE", "/api/comments/" + r2.get("comments").get(2).get("id").asLong(), null, 200);

        call(milan, "DELETE", "/api/comments/" + commentId, null, 403); // not theirs, not their post
        call(bikash, "DELETE", "/api/comments/" + commentId, null, 200); // post author can tidy their post
        assertEquals(0, call(bikash, "GET", "/api/posts/" + pub, null, 200).get("commentCount").asInt());

        // Blocking hides that person's posts from you.
        long bikashId = call(bikash, "GET", "/api/me", null, 200).get("id").asLong();
        call(outsider, "POST", "/api/blocks/" + bikashId, null, 200);
        assertFalse(call(outsider, "GET", "/api/feed", null, 200).toString().contains("Best momo"));
        call(outsider, "DELETE", "/api/blocks/" + bikashId, null, 200);

        // Reports accept posts; only the author can delete; deleted posts disappear.
        call(milan, "POST", "/api/reports", "{\"targetType\":\"POST\",\"targetId\":" + pub + ",\"reason\":\"Spam\"}", 200);
        call(milan, "DELETE", "/api/posts/" + grp, null, 403);
        call(bikash, "DELETE", "/api/posts/" + grp, null, 200);
        call(milan, "GET", "/api/posts/" + grp, null, 404);
    }

    @Test
    @org.junit.jupiter.api.Order(7)
    void ownerLeavesByChoosingNewOwnerAndArchiveIsReversible() throws Exception {
        String nisha = login("9800000005");
        String guest = login("9800000061");
        long gid = call(nisha, "POST", "/api/groups", "{\"name\":\"Trek crew\"}", 200).get("id").asLong();
        String code = call(nisha, "GET", "/api/groups/" + gid + "/invite", null, 200).get("code").asText();
        call(guest, "POST", "/api/invites/accept", "{\"code\":\"" + code + "\"}", 200);
        long guestId = call(guest, "GET", "/api/me", null, 200).get("id").asLong();
        long nishaId = call(nisha, "GET", "/api/me", null, 200).get("id").asLong();

        // Money open in the group is visible before leaving.
        long bill = call(nisha, "POST", "/api/expenses", "{\"clientRequestId\":\"trek-1\",\"groupId\":" + gid
                + ",\"title\":\"Permits\",\"totalMinor\":40000,\"splitMode\":\"EQUAL\",\"shares\":[{\"userId\":" + nishaId + "},{\"userId\":" + guestId + "}]}", 200)
                .get("expenseId").asLong();
        assertEquals(20000, call(guest, "GET", "/api/groups/" + gid, null, 200).get("myMoney").get("owe").asLong());
        assertEquals("Nisha", call(guest, "GET", "/api/groups/" + gid, null, 200).get("owner").get("name").asText().split(" ")[0]);

        // Archive blocks new bills; reopening allows them again.
        call(nisha, "POST", "/api/groups/" + gid + "/archive", "{\"value\":true}", 200);
        assertEquals("GROUP_ARCHIVED", call(nisha, "POST", "/api/expenses", "{\"clientRequestId\":\"trek-2\",\"groupId\":" + gid
                + ",\"title\":\"x\",\"totalMinor\":100,\"splitMode\":\"EQUAL\",\"shares\":[{\"userId\":" + nishaId + "}]}", 409).get("code").asText());
        call(guest, "POST", "/api/groups/" + gid + "/archive", "{\"value\":false}", 403); // only the owner
        call(nisha, "POST", "/api/groups/" + gid + "/archive", "{\"value\":false}", 200);

        // The owner can't just leave, but can hand over and leave in one step.
        assertEquals("OWNER_MUST_TRANSFER", call(nisha, "POST", "/api/groups/" + gid + "/leave", "{}", 409).get("code").asText());
        JsonNode left = call(nisha, "POST", "/api/groups/" + gid + "/leave", "{\"newOwnerId\":" + guestId + "}", 200);
        assertTrue(left.get("outstandingRecords").asBoolean()); // the guest still owes Nisha, so she keeps access to that bill
        assertTrue(call(guest, "GET", "/api/groups/" + gid, null, 200).get("isOwner").asBoolean());
        // The bill stays payable after the payer left.
        call(guest, "GET", "/api/expenses/" + bill, null, 200);
    }

    @Test
    @org.junit.jupiter.api.Order(8)
    void readReceiptsShowWhoHasSeenAMessage() throws Exception {
        String bikash = login("9800000001");
        String milan = login("9800000003");
        String riya = login("9800000004");
        long gid = 0;
        for (JsonNode g : call(bikash, "GET", "/api/groups", null, 200)) if (g.get("name").asText().equals("Friday Friends")) gid = g.get("id").asLong();
        // Start from "everything read" for the readers.
        JsonNode before = call(milan, "GET", "/api/groups/" + gid + "/messages", null, 200);
        call(milan, "POST", "/api/groups/" + gid + "/read", "{\"messageId\":" + before.get(before.size() - 1).get("id").asLong() + "}", 200);
        call(riya, "POST", "/api/groups/" + gid + "/read", "{\"messageId\":" + before.get(before.size() - 1).get("id").asLong() + "}", 200);

        long mid = call(bikash, "POST", "/api/groups/" + gid + "/messages", "{\"body\":\"Who is in for Sunday?\",\"clientId\":\"rr-1\"}", 200).get("id").asLong();
        JsonNode mine = call(bikash, "POST", "/api/groups/" + gid + "/messages", "{\"body\":\"Who is in for Sunday?\",\"clientId\":\"rr-1\"}", 200);
        assertEquals(0, mine.get("seenCount").asInt());
        assertTrue(mine.get("recipientCount").asInt() >= 2);

        // Unread for Milan: flagged on the message and counted in the group list.
        JsonNode list = call(milan, "GET", "/api/groups/" + gid + "/messages", null, 200);
        assertTrue(list.get(list.size() - 1).get("unread").asBoolean());
        long unread = 0;
        for (JsonNode g : call(milan, "GET", "/api/groups", null, 200)) if (g.get("id").asLong() == gid) unread = g.get("unreadCount").asLong();
        assertEquals(1, unread);

        // Milan reads it: Bikash sees 1 seen; the list says who.
        call(milan, "POST", "/api/groups/" + gid + "/read", "{\"messageId\":" + mid + "}", 200);
        JsonNode after = call(bikash, "GET", "/api/groups/" + gid + "/messages", null, 200);
        assertEquals(1, after.get(after.size() - 1).get("seenCount").asInt());
        JsonNode seen = call(bikash, "GET", "/api/messages/" + mid + "/seen", null, 200);
        assertEquals("Milan", seen.get("seen").get(0).get("user").get("name").asText().split(" ")[0]);
        assertTrue(seen.get("notSeen").toString().contains("Riya"));
        call(milan, "GET", "/api/messages/" + mid + "/seen", null, 403);
        // Reading never goes backwards.
        assertEquals(mid, call(milan, "POST", "/api/groups/" + gid + "/read", "{\"messageId\":" + before.get(0).get("id").asLong() + "}", 200).get("lastReadId").asLong());
    }

    @Test
    @org.junit.jupiter.api.Order(9)
    void chatSaysYouAndNeedsYouCanLeaveTheDashboard() throws Exception {
        String bikash = login("9800000001");
        String milan = login("9800000003");
        long gid = 0;
        for (JsonNode g : call(bikash, "GET", "/api/groups", null, 200)) if (g.get("name").asText().equals("Friday Friends")) gid = g.get("id").asLong();

        // My own last message reads "You: …" in the chat list; others see my name.
        call(bikash, "POST", "/api/groups/" + gid + "/messages", "{\"body\":\"See you at 7\"}", 200);
        for (JsonNode g : call(bikash, "GET", "/api/groups", null, 200)) {
            if (g.get("id").asLong() == gid) assertEquals("You: See you at 7", g.get("lastMessage").get("text").asText());
        }
        for (JsonNode g : call(milan, "GET", "/api/groups", null, 200)) {
            if (g.get("id").asLong() == gid) assertTrue(g.get("lastMessage").get("text").asText().endsWith(": See you at 7"));
        }
        // System lines say "You" to the person who did it.
        call(bikash, "POST", "/api/groups/" + gid + "/appearance", "{\"name\":\"Friday Friends!\"}", 200);
        JsonNode mine = call(bikash, "GET", "/api/groups/" + gid + "/messages", null, 200);
        assertTrue(mine.get(mine.size() - 1).get("body").asText().startsWith("You changed the group name"), mine.get(mine.size() - 1).toString());
        JsonNode theirs = call(milan, "GET", "/api/groups/" + gid + "/messages", null, 200);
        assertTrue(theirs.get(theirs.size() - 1).get("body").asText().startsWith("Bikash changed the group name"));
        call(bikash, "POST", "/api/groups/" + gid + "/appearance", "{\"name\":\"Friday Friends\"}", 200);

        // Needs you: an item removed from the Dashboard stays in its chat; undo brings it back.
        JsonNode home = call(milan, "GET", "/api/home", null, 200);
        JsonNode item = null;
        for (JsonNode a : home.get("attention")) if (a.get("groupId").asLong() == gid) item = a;
        assertNotNull(item, home.toString());
        String key = item.get("key").asText();
        call(milan, "POST", "/api/home/dismiss", "{\"key\":\"" + key + "\"}", 200);
        call(milan, "POST", "/api/home/dismiss", "{\"key\":\"" + key + "\"}", 200); // double tap
        assertFalse(call(milan, "GET", "/api/home", null, 200).get("attention").toString().contains(key));
        assertTrue(call(milan, "GET", "/api/groups/" + gid + "/needs-you", null, 200).get("attention").toString().contains(key));
        call(milan, "POST", "/api/home/undismiss", "{\"key\":\"" + key + "\"}", 200);
        assertTrue(call(milan, "GET", "/api/home", null, 200).get("attention").toString().contains(key));
        call(login("9800000005"), "GET", "/api/groups/" + gid + "/needs-you", null, 404);
    }

    /** Long-poll helper: starts the wait and returns the answer once it arrives. */
    JsonNode events(String token, long gid, Long since) throws Exception {
        MvcResult started = mvc.perform(get("/api/groups/" + gid + "/events" + (since == null ? "" : "?since=" + since))
                .header("Authorization", "Bearer " + token)).andReturn();
        started.getAsyncResult(30_000);
        MvcResult done = mvc.perform(org.springframework.test.web.servlet.request.MockMvcRequestBuilders.asyncDispatch(started)).andReturn();
        assertEquals(200, done.getResponse().getStatus(), done.getResponse().getContentAsString());
        return json.readTree(done.getResponse().getContentAsString());
    }

    @Test
    @org.junit.jupiter.api.Order(10)
    void liveChatTypingPresenceAndTicks() throws Exception {
        String bikash = login("9800000001");
        String milan = login("9800000003");
        long gid = 0;
        for (JsonNode g : call(bikash, "GET", "/api/groups", null, 200)) if (g.get("name").asText().equals("Friday Friends")) gid = g.get("id").asLong();
        final long group = gid;

        // First call answers straight away with the current version and who's online (Milan just made a request).
        JsonNode first = events(bikash, gid, null);
        long v = first.get("version").asLong();
        long milanId = call(milan, "GET", "/api/me", null, 200).get("id").asLong();
        assertTrue(first.get("presence").get(String.valueOf(milanId)).get("online").asBoolean(), first.toString());

        // Waiting: a message from Milan wakes Bikash's open chat at once, with the new message id.
        var waiter = java.util.concurrent.CompletableFuture.supplyAsync(() -> {
            try { return events(bikash, group, v); } catch (Exception e) { throw new RuntimeException(e); }
        });
        Thread.sleep(300);
        assertFalse(waiter.isDone());
        long mid = call(milan, "POST", "/api/groups/" + gid + "/messages", "{\"body\":\"On my way\"}", 200).get("id").asLong();
        JsonNode woke = waiter.get(5, java.util.concurrent.TimeUnit.SECONDS);
        assertEquals(mid, woke.get("latestMessageId").asLong());
        assertTrue(woke.get("version").asLong() > v);

        // Typing shows to others (not to the typist) and clears when they stop.
        call(milan, "POST", "/api/groups/" + gid + "/typing", "{\"typing\":true}", 200);
        assertEquals("Milan", events(bikash, gid, null).get("typing").get(0).get("name").asText());
        assertEquals(0, events(milan, gid, null).get("typing").size());
        call(milan, "POST", "/api/groups/" + gid + "/typing", "{\"typing\":false}", 200);
        assertEquals(0, events(bikash, gid, null).get("typing").size());

        // Ticks: Bikash's message is delivered to members whose app is open, and seen once they read it.
        long mine = call(bikash, "POST", "/api/groups/" + gid + "/messages", "{\"body\":\"Great\"}", 200).get("id").asLong();
        call(milan, "GET", "/api/me", null, 200); // Milan's app is open
        JsonNode list = call(bikash, "GET", "/api/groups/" + gid + "/messages", null, 200);
        JsonNode m = list.get(list.size() - 1);
        assertEquals(mine, m.get("id").asLong());
        assertTrue(m.get("deliveredCount").asInt() >= 1, m.toString());
        call(milan, "POST", "/api/groups/" + gid + "/read", "{\"messageId\":" + mine + "}", 200);
        list = call(bikash, "GET", "/api/groups/" + gid + "/messages", null, 200);
        assertTrue(list.get(list.size() - 1).get("seenCount").asInt() >= 1);

        // Last seen instead of "joined" for other members.
        JsonNode members = call(bikash, "GET", "/api/groups/" + gid, null, 200).get("members");
        for (JsonNode mem : members) {
            if (!mem.get("isMe").asBoolean() && mem.get("user").get("id").asLong() == milanId) assertTrue(mem.get("online").asBoolean());
        }
        call(login("9800000005"), "GET", "/api/groups/" + gid + "/events", null, 404);
    }

    @Autowired np.groupexpenses.common.AppSettings settings;

    @Test
    void earlyAccessVersionsOnlyApplyToListedPhones() throws Exception {
        settings.set(np.groupexpenses.common.AppSettings.MIN_VERSION, "16");
        settings.set(np.groupexpenses.common.AppSettings.LATEST_VERSION, "16");
        settings.set(np.groupexpenses.common.AppSettings.EARLY_PHONES, "+977 9800000004, 9811111111");
        settings.set(np.groupexpenses.common.AppSettings.EARLY_MIN_VERSION, "17");
        settings.set(np.groupexpenses.common.AppSettings.EARLY_LATEST_VERSION, "17");
        try {
            assertEquals(17, call(login("9800000004"), "GET", "/api/app/version", null, 200).get("minVersionCode").asInt());
            assertEquals(16, call(login("9800000003"), "GET", "/api/app/version", null, 200).get("minVersionCode").asInt());
            assertEquals(16, call(null, "GET", "/api/app/version", null, 200).get("minVersionCode").asInt());
            assertEquals(16, call("not-a-token", "GET", "/api/app/version", null, 200).get("minVersionCode").asInt());
        } finally {
            for (String k : new String[] {np.groupexpenses.common.AppSettings.MIN_VERSION, np.groupexpenses.common.AppSettings.LATEST_VERSION,
                    np.groupexpenses.common.AppSettings.EARLY_PHONES, np.groupexpenses.common.AppSettings.EARLY_MIN_VERSION,
                    np.groupexpenses.common.AppSettings.EARLY_LATEST_VERSION}) settings.set(k, null);
        }
    }

    @Test
    void deleteForMeAndDeleteChatInOneToOne() throws Exception {
        String a = login("9811000021"), b = login("9811000022");
        long bId = call(b, "GET", "/api/me", null, 200).get("id").asLong();
        long gid = call(a, "POST", "/api/chats/direct", "{\"userId\":" + bId + "}", 200).get("id").asLong();
        long m1 = call(a, "POST", "/api/groups/" + gid + "/messages", "{\"body\":\"hello\"}", 200).get("id").asLong();
        long m2 = call(b, "POST", "/api/groups/" + gid + "/messages", "{\"body\":\"hi back\"}", 200).get("id").asLong();

        // Delete for me: works on someone else's message, and only for me.
        call(a, "POST", "/api/messages/" + m2 + "/hide", null, 200);
        assertEquals(1, call(a, "GET", "/api/groups/" + gid + "/messages", null, 200).size());
        assertEquals(2, call(b, "GET", "/api/groups/" + gid + "/messages", null, 200).size());

        // Delete chat: gone from my list and history; the other person keeps everything.
        call(a, "POST", "/api/groups/" + gid + "/clear", null, 200);
        assertEquals(0, call(a, "GET", "/api/groups/" + gid + "/messages", null, 200).size());
        boolean listed = false;
        for (JsonNode g : call(a, "GET", "/api/groups", null, 200)) listed |= g.get("id").asLong() == gid;
        assertFalse(listed);
        assertEquals(2, call(b, "GET", "/api/groups/" + gid + "/messages", null, 200).size());

        // A new message brings the chat back, starting empty.
        call(b, "POST", "/api/groups/" + gid + "/messages", "{\"body\":\"you there?\"}", 200);
        JsonNode mine = call(a, "GET", "/api/groups/" + gid + "/messages", null, 200);
        assertEquals(1, mine.size());
        assertEquals("you there?", mine.get(0).get("body").asText());
        listed = false;
        for (JsonNode g : call(a, "GET", "/api/groups", null, 200)) listed |= g.get("id").asLong() == gid;
        assertTrue(listed);
        assertTrue(m1 > 0);

        // Groups can't be "deleted" this way.
        long group = call(a, "POST", "/api/groups", "{\"name\":\"Trip\"}", 200).get("id").asLong();
        call(a, "POST", "/api/groups/" + group + "/clear", null, 400);
    }

    @Test
    void everyoneHasAJhamgatChatTheyCanReadButNotPostToDeleteOrBlock() throws Exception {
        String t = login("9800000077");
        call(t, "PUT", "/api/me", "{\"displayName\":\"Sita Test\",\"acceptTerms\":true}", 200);
        JsonNode official = null;
        for (JsonNode g : call(t, "GET", "/api/groups", null, 200)) {
            if ("DIRECT".equals(g.get("kind").asText()) && g.get("peer") != null && g.get("peer").get("official").asBoolean()) official = g;
        }
        assertNotNull(official);
        long gid = official.get("id").asLong();
        JsonNode msgs = call(t, "GET", "/api/groups/" + gid + "/messages", null, 200);
        assertTrue(msgs.toString().contains("Namaste Sita"), msgs.toString());
        call(t, "POST", "/api/groups/" + gid + "/messages", "{\"body\":\"Hello team\",\"clientRequestId\":\"o1\"}", 403);
        call(t, "POST", "/api/groups/" + gid + "/clear", null, 400);
        call(t, "POST", "/api/groups/" + gid + "/leave", null, 400);
        call(t, "POST", "/api/blocks/" + official.get("peer").get("id").asLong(), null, 400);
        // Loading the list again doesn't make a second chat or a second welcome.
        int count = 0;
        for (JsonNode g : call(t, "GET", "/api/groups", null, 200)) if (g.get("peer") != null && g.get("peer").get("official").asBoolean()) count++;
        assertEquals(1, count);
    }

    @Autowired np.groupexpenses.assistant.AssistantService assistant;
    @Autowired np.groupexpenses.assistant.AssistantController assistantJobs;
    @Autowired np.groupexpenses.assistant.AssistantEntities.ReminderRepository reminderRepo;

    @Test
    void assistantSetsRemindersRemembersAndDeliversIntoTheJhamgatChat() throws Exception {
        String t = login("9800000066");
        call(t, "PUT", "/api/me", "{\"displayName\":\"Gita Test\",\"acceptTerms\":true}", 200);
        long me = call(t, "GET", "/api/me", null, 200).get("id").asLong();
        String soon = java.time.LocalDateTime.now(np.groupexpenses.assistant.AssistantService.NEPAL).plusMinutes(5).withSecond(0).withNano(0).toString();
        String ok = assistant.runTool(me, "set_reminder", java.util.Map.of("text", "Call mum", "when", soon));
        assertTrue(ok.startsWith("Reminder "), ok);
        // The past and the far future are refused.
        String past = java.time.LocalDateTime.now(np.groupexpenses.assistant.AssistantService.NEPAL).minusHours(1).toString();
        assertThrows(np.groupexpenses.common.ApiException.class, () -> assistant.runTool(me, "set_reminder", java.util.Map.of("text", "x", "when", past)));
        assertTrue(assistant.runTool(me, "remember", java.util.Map.of("fact", "Sita's birthday is 3 March")).startsWith("Saved"));
        JsonNode st = call(t, "GET", "/api/assistant", null, 200);
        assertEquals(1, st.get("reminders").size());
        assertEquals(1, st.get("memories").size());
        assertEquals(10, st.get("limits").get("dailyMessages").asInt());

        // Due now: the job posts it in the person's Jhamgat chat, once.
        var r = reminderRepo.findByUserIdAndStatusOrderByDueAtAsc(me, np.groupexpenses.assistant.AssistantEntities.Reminder.Status.PENDING).get(0);
        r.setDueAt(java.time.Instant.now().minusSeconds(1));
        reminderRepo.save(r);
        assistantJobs.deliver();
        assistantJobs.deliver();
        long gid = -1;
        for (JsonNode g : call(t, "GET", "/api/groups", null, 200)) {
            if (g.get("peer") != null && g.get("peer").get("official").asBoolean()) gid = g.get("id").asLong();
        }
        JsonNode msgs = call(t, "GET", "/api/groups/" + gid + "/messages", null, 200);
        int count = 0;
        for (JsonNode m : msgs) if (m.get("body") != null && m.get("body").asText().equals("⏰ Reminder: Call mum")) count++;
        assertEquals(1, count, msgs.toString());
        assertEquals(0, call(t, "GET", "/api/assistant", null, 200).get("reminders").size());
        // Someone else can't cancel or see it.
        call(login("9800000067"), "DELETE", "/api/assistant/reminders/" + r.getId(), null, 404);
    }
}
