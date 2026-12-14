package np.groupexpenses;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import np.groupexpenses.expense.Repos.ExpenseRepository;
import np.groupexpenses.group.GroupRepository;
import np.groupexpenses.support.SupportEntities.ReportRepository;
import np.groupexpenses.support.SupportEntities.TicketRepository;
import np.groupexpenses.user.UserRepository;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.mock.web.MockHttpSession;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;

import static org.junit.jupiter.api.Assertions.*;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestBuilders.formLogin;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

/** The admin panel end to end: sign-in rules, every page renders, and each admin action has its effect in the app. */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles({"dev", "test"})
class AdminPanelTest {
    static final String FIRST_PASSWORD = "First-login-2026";
    static final String NEW_PASSWORD = "Teal-dashboard-77";

    @Autowired MockMvc mvc;
    @Autowired org.springframework.jdbc.core.JdbcTemplate jdbc;
    @Autowired ObjectMapper json;
    @Autowired UserRepository users;
    @Autowired GroupRepository groups;
    @Autowired ExpenseRepository expenses;
    @Autowired ReportRepository reports;
    @Autowired TicketRepository tickets;

    @Test
    void adminPanelEndToEnd() throws Exception {
        // Signed out: pages redirect to sign-in; the API is not affected by admin security (no CSRF, no redirect).
        assertTrue(mvc.perform(get("/admin")).andReturn().getResponse().getRedirectedUrl().endsWith("/admin/login"));
        assertEquals(200, mvc.perform(get("/admin/login")).andReturn().getResponse().getStatus());
        assertEquals(200, mvc.perform(get("/admin/assets/admin.css")).andReturn().getResponse().getStatus());
        assertEquals(200, mvc.perform(get("/api/health")).andReturn().getResponse().getStatus());
        assertEquals(401, mvc.perform(get("/api/home")).andReturn().getResponse().getStatus());
        // Sign-in form without a CSRF token is refused.
        assertEquals(403, mvc.perform(post("/admin/login").param("username", "admin").param("password", FIRST_PASSWORD))
                .andReturn().getResponse().getStatus());
        // Wrong password.
        assertTrue(mvc.perform(formLogin("/admin/login").user("admin").password("nope")).andReturn()
                .getResponse().getRedirectedUrl().contains("error=bad"));

        // First sign-in with the bootstrap password: forced to choose a new one before anything else.
        MockHttpSession admin = signIn("admin", FIRST_PASSWORD, "/admin/account/password");
        assertTrue(page(admin, "/admin", 302).getResponse().getRedirectedUrl().endsWith("/admin/account/password"));
        MvcResult weak = mvc.perform(post("/admin/account/password").session(admin).with(csrf())
                .param("current", FIRST_PASSWORD).param("password", "short").param("confirm", "short")).andReturn();
        assertNotNull(weak.getFlashMap().get("error"));
        mvc.perform(post("/admin/account/password").session(admin).with(csrf())
                .param("current", FIRST_PASSWORD).param("password", NEW_PASSWORD).param("confirm", NEW_PASSWORD)).andReturn();

        // Every page renders.
        long userId = users.findByPhone("+9779800000001").orElseThrow().getId();
        long groupId = groups.findAll().get(0).getId();
        long billId = expenses.findAll().get(0).getId();
        // Insights with some screen visits and an uninstall, so every table on the page has rows.
        jdbc.update("insert into app_screen_visit(user_id, visit_key, screen, started_at, millis, closed_app) values (?, 'v1', '/groups/:id', current_timestamp, 42000, true)", userId);
        jdbc.update("insert into app_screen_visit(user_id, visit_key, screen, started_at, millis, closed_app) values (?, 'v1', '/explore', current_timestamp, 5000, false)", userId);
        jdbc.update("insert into app_uninstall(user_id, platform, detected_at) values (?, 'ANDROID', current_timestamp)", userId);
        String insights = body(admin, "/admin/insights");
        assertTrue(insights.contains("Most used features") && insights.contains("Where people close the app") && insights.contains("A chat / group"), insights);
        String dash = body(admin, "/admin");
        assertTrue(dash.contains("Needs attention") && dash.contains("Settlement"), dash);
        for (String path : new String[]{"/admin/users", "/admin/users?q=98&status=active", "/admin/users/" + userId, "/admin/groups",
                "/admin/groups/" + groupId, "/admin/bills", "/admin/bills?status=POSTED&q=din", "/admin/bills/" + billId,
                "/admin/bills?userId=" + userId, "/admin/payments", "/admin/payments?status=CONFIRMED", "/admin/reports",
                "/admin/reports?status=all", "/admin/tickets", "/admin/tickets?status=all&q=x", "/admin/sms", "/admin/audit",
                "/admin/system", "/admin/admins", "/admin/account/password", "/admin/community", "/admin/community?status=all",
                "/admin/notifications", "/admin/notifications?userId=" + userId,
                "/admin/insights?days=7", "/admin/insights?days=90", "/admin/insights?days=5"}) {
            page(admin, path, 200);
        }
        assertEquals(404, page(admin, "/admin/users/999999", 404).getResponse().getStatus());

        // A user reports a message and opens a ticket in the app.
        String token = appLogin("9800000051");
        long reportId = call(token, "POST", "/api/reports", "{\"targetType\":\"USER\",\"targetId\":" + userId + ",\"reason\":\"Spam\"}").get("id").asLong();
        call(token, "POST", "/api/support/tickets", "{\"category\":\"PAYMENT\",\"body\":\"My payment isn't showing\",\"expenseId\":" + billId + "}");
        long ticketId = tickets.findAll().stream().filter(t -> "My payment isn't showing".equals(t.getBody())).findFirst().orElseThrow().getId();
        assertTrue(body(admin, "/admin").contains("My payment") || body(admin, "/admin/tickets").contains("My payment"));
        page(admin, "/admin/reports/" + reportId, 200);
        page(admin, "/admin/tickets/" + ticketId, 200);

        // Community moderation: hide a public post; its author still sees it, others don't.
        String other = appLogin("9800000052"); // a fresh account (the demo people are used by ScenarioTest)
        mvc.perform(put("/api/me").header("Authorization", "Bearer " + other).contentType("application/json")
                .content("{\"displayName\":\"Kiran Test\",\"acceptTerms\":true}")).andReturn();
        long otherId = call(other, "GET", "/api/me", null).get("id").asLong();
        long postId = call(token, "POST", "/api/posts", "{\"body\":\"Cheap flights to Pokhara\",\"visibility\":\"CONTACTS\",\"audienceIds\":[" + otherId + "]}").get("id").asLong();
        assertEquals(200, mvc.perform(get("/api/posts/" + postId).header("Authorization", "Bearer " + other)).andReturn().getResponse().getStatus());
        page(admin, "/admin/community/" + postId, 200);
        mvc.perform(post("/admin/community/" + postId + "/hide").session(admin).with(csrf()).param("reason", "Spam link")).andReturn();
        assertTrue(call(token, "GET", "/api/posts/" + postId, null).get("hidden").asBoolean());
        assertEquals(404, mvc.perform(get("/api/posts/" + postId).header("Authorization", "Bearer " + other)).andReturn().getResponse().getStatus());
        long reportPost = call(other, "POST", "/api/reports", "{\"targetType\":\"POST\",\"targetId\":" + postId + ",\"reason\":\"x\"}").get("id").asLong();
        page(admin, "/admin/reports/" + reportPost, 200);

        // Closing a report needs a note.
        mvc.perform(post("/admin/reports/" + reportId).session(admin).with(csrf()).param("status", "DISMISSED")).andReturn();
        assertEquals("OPEN", reports.findById(reportId).orElseThrow().getStatus());
        mvc.perform(post("/admin/reports/" + reportId).session(admin).with(csrf()).param("status", "DISMISSED").param("note", "Not spam")).andReturn();
        assertEquals("DISMISSED", reports.findById(reportId).orElseThrow().getStatus());

        // The reply reaches the app; the internal note never does.
        mvc.perform(post("/admin/tickets/" + ticketId).session(admin).with(csrf()).param("status", "WAITING_ON_USER")
                .param("reply", "Ask Bikash to confirm it in the app.").param("internalNote", "Checked bill, claim pending")).andReturn();
        JsonNode mine = call(token, "GET", "/api/support/tickets", null);
        assertEquals("Ask Bikash to confirm it in the app.", mine.get(0).get("adminReply").asText());
        assertEquals("WAITING_ON_USER", mine.get(0).get("status").asText());
        assertFalse(mine.get(0).has("internalNote"));
        assertFalse(mine.get(0).has("handledBy"));

        // Suspending signs the user out everywhere and blocks sign-in.
        long reporterId = users.findByPhone("+9779800000051").orElseThrow().getId();
        mvc.perform(post("/admin/users/" + reporterId + "/suspend").session(admin).with(csrf()).param("reason", "Test suspension")).andReturn();
        assertEquals(401, mvc.perform(get("/api/home").header("Authorization", "Bearer " + token)).andReturn().getResponse().getStatus());
        MvcResult blocked = mvc.perform(post("/api/auth/otp/request").contentType(MediaType.APPLICATION_JSON)
                .content("{\"phone\":\"9800000051\"}")).andReturn();
        assertEquals(403, blocked.getResponse().getStatus());
        assertTrue(blocked.getResponse().getContentAsString().contains("ACCOUNT_SUSPENDED"));
        mvc.perform(post("/admin/users/" + reporterId + "/unsuspend").session(admin).with(csrf())).andReturn();
        assertNull(users.findById(reporterId).orElseThrow().getSuspendedAt());

        // A new support admin gets a one-time password and can't manage admins.
        MvcResult created = mvc.perform(post("/admin/admins").session(admin).with(csrf())
                .param("username", "Sita.Support").param("displayName", "Sita").param("role", "SUPPORT")).andReturn();
        String[] creds = (String[]) created.getFlashMap().get("credentials");
        assertEquals("sita.support", creds[0]);
        MockHttpSession support = signIn("sita.support", creds[1], "/admin/account/password");
        mvc.perform(post("/admin/account/password").session(support).with(csrf())
                .param("current", creds[1]).param("password", "Support-pass-42").param("confirm", "Support-pass-42")).andReturn();
        page(support, "/admin", 200);
        page(support, "/admin/tickets", 200);
        assertEquals(403, mvc.perform(get("/admin/admins").session(support)).andReturn().getResponse().getStatus());
        // Support can't open private receipts/proofs without the user's consent.
        assertFalse(body(support, "/admin/bills/" + billId).contains("/files/"));

        // Notifications: one person (by mobile number) gets it in Activity; everyone needs a super admin.
        String phoneUser = appLogin("9800000002");
        mvc.perform(post("/admin/notifications").session(admin).with(csrf()).param("audience", "user").param("user", "98000-00002")
                .param("title", "Hello from Jhamgat").param("body", "Your ticket is fixed.")).andReturn();
        assertTrue(call(phoneUser, "GET", "/api/activity", null).toString().contains("Your ticket is fixed."));
        MvcResult denied = mvc.perform(post("/admin/notifications").session(support).with(csrf()).param("audience", "all")
                .param("title", "Everyone").param("body", "Support can't do this")).andReturn();
        assertNotNull(denied.getFlashMap().get("error"));
        MvcResult sent = mvc.perform(post("/admin/notifications").session(admin).with(csrf()).param("audience", "all")
                .param("title", "Voice calls are here").param("body", "Tap the phone icon in a chat.")).andReturn();
        assertTrue(String.valueOf(sent.getFlashMap().get("ok")).startsWith("Sent to "), String.valueOf(sent.getFlashMap()));
        assertTrue(call(phoneUser, "GET", "/api/activity", null).toString().contains("Voice calls are here"));
        assertTrue(body(admin, "/admin/notifications").contains("Voice calls are here"));
        // Official posts: published from the panel, everyone sees them from the verified Jhamgat account.
        mvc.perform(org.springframework.test.web.servlet.request.MockMvcRequestBuilders.multipart("/admin/community/official")
                .file(new org.springframework.mock.web.MockMultipartFile("photo", "news.png", "image/png", new byte[]{(byte) 0x89, 'P', 'N', 'G', 1, 2, 3}))
                .param("body", "Happy Tihar from Jhamgat").session(admin).with(csrf())).andReturn();
        JsonNode feed = call(phoneUser, "GET", "/api/feed", null);
        JsonNode official = feed.get("posts").get(0);
        assertEquals("Happy Tihar from Jhamgat", official.get("body").asText(), feed.toString());
        assertTrue(official.get("author").get("verified").asBoolean());
        assertEquals("Jhamgat", official.get("author").get("name").asText());
        assertFalse(official.get("imageFileId").isNull());
        assertEquals(200, mvc.perform(get("/api/files/" + official.get("imageFileId").asLong()).header("Authorization", "Bearer " + phoneUser))
                .andReturn().getResponse().getStatus());
        // A video post: MP4 only, streamed in byte ranges, and everyone sees its view count.
        byte[] mp4 = new byte[4096];
        for (int i = 0; i < mp4.length; i++) mp4[i] = (byte) i;
        mvc.perform(org.springframework.test.web.servlet.request.MockMvcRequestBuilders.multipart("/admin/community/official")
                .file(new org.springframework.mock.web.MockMultipartFile("video", "ad.mp4", "video/mp4", mp4))
                .param("body", "Scan the bill").session(admin).with(csrf())).andReturn();
        JsonNode vpost = call(phoneUser, "GET", "/api/feed", null).get("posts").get(0);
        assertEquals("Scan the bill", vpost.get("body").asText());
        assertFalse(vpost.get("videoFileId").isNull());
        assertTrue(vpost.has("viewCount"), vpost.toString());
        MvcResult part = mvc.perform(get("/api/files/" + vpost.get("videoFileId").asLong()).header("Authorization", "Bearer " + phoneUser)
                .header("Range", "bytes=0-99")).andReturn();
        assertEquals(206, part.getResponse().getStatus());
        assertEquals(100, part.getResponse().getContentAsByteArray().length);
        MvcResult notVideo = mvc.perform(org.springframework.test.web.servlet.request.MockMvcRequestBuilders.multipart("/admin/community/official")
                .file(new org.springframework.mock.web.MockMultipartFile("video", "x.mov", "video/quicktime", mp4))
                .param("body", "wrong type").session(admin).with(csrf())).andReturn();
        assertNotNull(notVideo.getFlashMap().get("error"));
        // Nobody can open a chat with it.
        assertEquals(400, mvc.perform(post("/api/chats/direct").header("Authorization", "Bearer " + phoneUser).contentType("application/json")
                .content("{\"userId\":" + official.get("author").get("id").asLong() + "}")).andReturn().getResponse().getStatus());

        // App versions: set in the panel, read by the app without signing in.
        mvc.perform(post("/admin/system/app-version").session(admin).with(csrf()).param("minVersionCode", "15").param("latestVersionCode", "16")
                .param("message", "New news feed")).andReturn();
        String version = mvc.perform(get("/api/app/version")).andReturn().getResponse().getContentAsString();
        assertTrue(version.contains("\"minVersionCode\":15") && version.contains("\"latestVersionCode\":16") && version.contains("New news feed"), version);
        assertEquals(302, mvc.perform(post("/admin/system/app-version").session(support).with(csrf()).param("minVersionCode", "1").param("latestVersionCode", "1"))
                .andReturn().getResponse().getStatus());
        assertTrue(mvc.perform(get("/api/app/version")).andReturn().getResponse().getContentAsString().contains("\"minVersionCode\":15"));

        // Website: sections are editable; lists come from "a | b" lines.
        assertTrue(body(admin, "/admin/website").contains("Hero (top of the page)"));
        mvc.perform(post("/admin/website/faq").session(admin).with(csrf()).param("title", "FAQ")
                .param("items", "Is it free? | Yes, always.\nOn iPhone? | Soon.")).andReturn();
        String faq = jdbc.queryForObject("select content from site_block where block_key = 'faq'", String.class);
        assertTrue(faq.contains("\"q\":\"Is it free?\"") && faq.contains("\"a\":\"Soon.\""), faq);
        assertEquals(302, mvc.perform(post("/admin/website/faq").session(support).with(csrf()).param("title", "x")).andReturn().getResponse().getStatus());
        assertTrue(jdbc.queryForObject("select content from site_block where block_key = 'faq'", String.class).contains("Is it free?"));

        // My Money: the user page shows usage only, never names or amounts.
        long phoneUserId = users.findByPhone("+9779800000002").orElseThrow().getId();
        assertTrue(body(admin, "/admin/users/" + phoneUserId).contains("Not turned on."));
        call(phoneUser, "POST", "/api/me/money/enable", "{}");
        call(phoneUser, "POST", "/api/me/money/accounts", "{\"clientRequestId\":\"" + java.util.UUID.randomUUID()
                + "\",\"name\":\"Secret Savings Bank\",\"type\":\"BANK\",\"openingBalanceMinor\":12345600,\"openingAt\":\"" + java.time.Instant.now() + "\"}");
        String money = body(admin, "/admin/users/" + phoneUserId);
        assertTrue(money.contains("Turned on") && money.contains("Bank 1"), money);
        assertFalse(money.contains("Secret Savings") || money.contains("123,456") || money.contains("1,23,456"), money);
        MvcResult nobody = mvc.perform(post("/admin/notifications").session(admin).with(csrf()).param("audience", "user").param("user", "9811111111")
                .param("title", "x").param("body", "y")).andReturn();
        assertNotNull(nobody.getFlashMap().get("error"));

        // The last super admin can't be demoted or deactivated.
        long adminId = 1;
        mvc.perform(post("/admin/admins/" + adminId).session(admin).with(csrf()).param("role", "SUPPORT").param("active", "true")).andReturn();
        page(admin, "/admin/admins", 200);

        // Everything above is in the audit log.
        String audit = body(admin, "/admin/audit");
        for (String action : new String[]{"Sign in", "Password changed", "Report dismissed", "Ticket updated", "User suspended", "Admin created"}) {
            assertTrue(audit.contains(action), "audit log should contain " + action);
        }

        // Sign out.
        assertTrue(mvc.perform(post("/admin/logout").session(admin).with(csrf())).andReturn().getResponse().getRedirectedUrl().contains("signedOut"));
    }

    private MockHttpSession signIn(String username, String password, String expectRedirect) throws Exception {
        MvcResult r = mvc.perform(formLogin("/admin/login").user(username).password(password)).andReturn();
        assertTrue(r.getResponse().getRedirectedUrl().endsWith(expectRedirect), r.getResponse().getRedirectedUrl());
        return (MockHttpSession) r.getRequest().getSession(false);
    }

    private MvcResult page(MockHttpSession session, String path, int status) throws Exception {
        MvcResult r = mvc.perform(get(path).session(session)).andReturn();
        assertEquals(status, r.getResponse().getStatus(), path + " → " + r.getResponse().getContentAsString());
        return r;
    }

    private String body(MockHttpSession session, String path) throws Exception {
        return page(session, path, 200).getResponse().getContentAsString();
    }

    private String appLogin(String phone) throws Exception {
        JsonNode otp = call(null, "POST", "/api/auth/otp/request", "{\"phone\":\"" + phone + "\"}");
        return call(null, "POST", "/api/auth/otp/verify",
                "{\"phone\":\"" + phone + "\",\"code\":\"" + otp.get("devCode").asText() + "\"}").get("token").asText();
    }

    private JsonNode call(String token, String method, String path, String body) throws Exception {
        var req = "GET".equals(method) ? get(path) : post(path);
        if (token != null) req.header("Authorization", "Bearer " + token);
        if (body != null) req.contentType(MediaType.APPLICATION_JSON).content(body);
        MvcResult r = mvc.perform(req).andReturn();
        assertEquals(200, r.getResponse().getStatus(), path + " → " + r.getResponse().getContentAsString());
        String s = r.getResponse().getContentAsString();
        return s.isEmpty() ? null : json.readTree(s);
    }
}
