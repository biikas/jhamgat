package np.groupexpenses;

import com.fasterxml.jackson.databind.JsonNode;
import org.junit.jupiter.api.Test;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.ActiveProfiles;

import java.net.InetAddress;

import static org.junit.jupiter.api.Assertions.*;

/** Polls in group chats, and the safety rules of link previews. */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles({"dev", "test"})
class PollsLinksTest {
    @org.springframework.beans.factory.annotation.Autowired org.springframework.test.web.servlet.MockMvc mvc;
    @org.springframework.beans.factory.annotation.Autowired com.fasterxml.jackson.databind.ObjectMapper json;
    @org.springframework.beans.factory.annotation.Autowired np.groupexpenses.auth.OtpChallengeRepository challenges;

    JsonNode call(String token, String method, String path, String body, int expect) throws Exception {
        var req = switch (method) {
            case "GET" -> org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get(path);
            case "PATCH" -> org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch(path);
            default -> org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post(path);
        };
        req.header("User-Agent", "okhttp");
        if (token != null) req.header("Authorization", "Bearer " + token);
        if (body != null) req.contentType(org.springframework.http.MediaType.APPLICATION_JSON).content(body);
        var r = mvc.perform(req).andReturn();
        String text = r.getResponse().getContentAsString();
        assertEquals(expect, r.getResponse().getStatus(), method + " " + path + " -> " + text);
        return text.isEmpty() ? json.nullNode() : json.readTree(text);
    }

    String signIn(String phone, boolean desktop) throws Exception {
        challenges.deleteAll();
        String code = call(null, "POST", "/api/auth/otp/request", "{\"phone\":\"" + phone + "\"}", 200).get("devCode").asText();
        return call(null, "POST", "/api/auth/otp/verify", "{\"phone\":\"" + phone + "\",\"code\":\"" + code + "\"}", 200).get("token").asText();
    }

    @Test
    void pollsInAGroupChat() throws Exception {
        String a = signIn("9800000004", false), b = signIn("9800000005", false);
        long bid = call(b, "GET", "/api/me", null, 200).get("id").asLong();
        long gid = call(a, "POST", "/api/groups", "{\"name\":\"Trek\",\"memberIds\":[" + bid + "]}", 200).get("id").asLong();

        call(a, "POST", "/api/groups/" + gid + "/polls", "{\"question\":\"Where?\",\"options\":[\"Poon Hill\",\" poon hill \"]}", 400);
        JsonNode p = call(a, "POST", "/api/groups/" + gid + "/polls",
                "{\"question\":\"Where to go?\",\"options\":[\"Poon Hill\",\"Mardi\",\"ABC\"],\"allowAdd\":true,\"closeInHours\":24}", 200);
        long pid = p.get("id").asLong();
        assertEquals(3, p.get("options").size());
        assertFalse(p.get("closed").asBoolean());
        long o1 = p.get("options").get(0).get("id").asLong(), o2 = p.get("options").get(1).get("id").asLong();

        // The chat shows a poll card; apps without polls see the text.
        JsonNode msg = null;
        for (JsonNode m : call(b, "GET", "/api/groups/" + gid + "/messages", null, 200)) if (m.has("poll")) msg = m;
        assertNotNull(msg);
        assertTrue(msg.get("body").asText().startsWith("📊 Poll: Where to go?"));
        JsonNode list = call(b, "GET", "/api/groups", null, 200);
        for (JsonNode g : list) if (g.get("id").asLong() == gid) assertTrue(g.get("lastMessage").get("text").asText().contains("📊 Poll: Where to go?"), g.toString());
        call(a, "PATCH", "/api/messages/" + msg.get("id").asLong(), "{\"body\":\"edited\"}", 403);

        // One answer only; changing it moves the vote.
        call(b, "POST", "/api/polls/" + pid + "/vote", "{\"optionIds\":[" + o1 + "," + o2 + "]}", 400);
        JsonNode v = call(b, "POST", "/api/polls/" + pid + "/vote", "{\"optionIds\":[" + o1 + "]}", 200);
        assertEquals(1, v.get("options").get(0).get("votes").asInt());
        assertTrue(v.get("options").get(0).get("mine").asBoolean());
        assertEquals(bid, v.get("options").get(0).get("voters").get(0).get("id").asLong());
        v = call(b, "POST", "/api/polls/" + pid + "/vote", "{\"optionIds\":[" + o2 + "]}", 200);
        assertEquals(0, v.get("options").get(0).get("votes").asInt());
        assertEquals(1, v.get("options").get(1).get("votes").asInt());
        assertEquals(1, v.get("voters").asInt());

        // Members may add an option when the creator allows it.
        v = call(b, "POST", "/api/polls/" + pid + "/options", "{\"text\":\"Langtang\"}", 200);
        assertEquals(4, v.get("options").size());
        call(b, "POST", "/api/polls/" + pid + "/options", "{\"text\":\"langtang\"}", 409);

        // Only the creator (or an admin) closes it; then no more votes.
        call(b, "POST", "/api/polls/" + pid + "/close", null, 403);
        assertTrue(call(a, "POST", "/api/polls/" + pid + "/close", null, 200).get("closed").asBoolean());
        call(b, "POST", "/api/polls/" + pid + "/vote", "{\"optionIds\":[" + o1 + "]}", 409);

        // Anonymous, several answers.
        JsonNode q = call(a, "POST", "/api/groups/" + gid + "/polls", "{\"question\":\"Food?\",\"options\":[\"Momo\",\"Thakali\"],\"multiple\":true,\"anonymous\":true}", 200);
        long q1 = q.get("options").get(0).get("id").asLong(), q2 = q.get("options").get(1).get("id").asLong();
        JsonNode w = call(b, "POST", "/api/polls/" + q.get("id").asLong() + "/vote", "{\"optionIds\":[" + q1 + "," + q2 + "]}", 200);
        assertEquals(1, w.get("options").get(1).get("votes").asInt());
        assertFalse(w.get("options").get(0).has("voters"), "anonymous polls don't say who voted");
        call(b, "POST", "/api/polls/" + q.get("id").asLong() + "/options", "{\"text\":\"Pizza\"}", 403);

        // Outsiders can't see or vote.
        String c = signIn("9800000006", false);
        call(c, "GET", "/api/polls/" + pid, null, 404);
    }

    @Test
    void linkPreviewsOnlyReachThePublicInternet() throws Exception {
        String a = signIn("9800000004", false);
        for (String url : new String[]{"http://127.0.0.1/", "http://localhost:18080/api/me", "http://172.16.56.111/", "http://10.0.0.1/",
                "http://169.254.169.254/latest/meta-data/", "file:///etc/passwd", "http://[::1]/", "http://103.198.9.103:7788/", "ftp://example.com/"}) {
            call(a, "GET", "/api/link-preview?url=" + java.net.URLEncoder.encode(url, "UTF-8"), null, 204);
        }
        call(null, "GET", "/api/link-preview?url=https%3A%2F%2Fexample.com", null, 401);
        var isPublic = Class.forName("np.groupexpenses.link.SafeFetch").getDeclaredMethod("isPublic", InetAddress.class);
        isPublic.setAccessible(true);
        for (String ip : new String[]{"127.0.0.1", "10.1.2.3", "172.16.56.111", "192.168.1.1", "100.64.0.1", "169.254.169.254", "0.0.0.0", "::1", "fc00::1", "fe80::1", "::ffff:10.0.0.1", "103.198.9.222"}) {
            assertFalse((boolean) isPublic.invoke(null, InetAddress.getByName(ip)), ip);
        }
        for (String ip : new String[]{"1.1.1.1", "142.250.190.78", "2606:4700:4700::1111"}) {
            assertTrue((boolean) isPublic.invoke(null, InetAddress.getByName(ip)), ip);
        }
        assertEquals("Tom & Jerry’s show — 2", np.groupexpenses.link.LinkPreviewController.clean("Tom &amp; Jerry&#8217;s  show &mdash; <b>2</b>"));
    }
}
