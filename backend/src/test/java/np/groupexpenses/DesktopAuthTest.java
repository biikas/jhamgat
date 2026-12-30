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

import static org.junit.jupiter.api.Assertions.*;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;

/** The Jhamgat desktop app: QR linking and SMS sign-in straight against the API, without the web server's secret. */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles({"dev", "test"})
class DesktopAuthTest {
    static final String MAC = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) JhamgatDesktop/0.2.0 Chrome/140.0 Electron/45.7.0 Safari/537.36";
    static final String WIN = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) JhamgatDesktop/0.2.0 Chrome/140.0 Electron/45.7.0 Safari/537.36";

    @Autowired MockMvc mvc;
    @Autowired ObjectMapper json;
    @Autowired np.groupexpenses.auth.OtpChallengeRepository challenges;

    JsonNode call(String token, String method, String path, String body, int expect) throws Exception {
        var req = switch (method) {
            case "GET" -> get(path);
            case "DELETE" -> delete(path);
            default -> post(path);
        };
        req.header("User-Agent", path.contains("desktop") || (body != null && body.contains("DESKTOP")) ? MAC : "okhttp");
        if (token != null) req.header("Authorization", "Bearer " + token);
        if (body != null) req.contentType(MediaType.APPLICATION_JSON).content(body);
        MvcResult r = mvc.perform(req).andReturn();
        String text = r.getResponse().getContentAsString();
        assertEquals(expect, r.getResponse().getStatus(), method + " " + path + " -> " + text);
        return text.isEmpty() ? json.nullNode() : json.readTree(text);
    }

    /** Leave no resend wait behind for the other test classes, which sign the same demo numbers in. */
    @org.junit.jupiter.api.AfterEach
    void forgetCodes() { challenges.deleteAll(); }

    String code(String phone) throws Exception {
        challenges.deleteAll(); // the 60-second resend wait is per number; these tests sign one number in twice
        return call(null, "POST", "/api/auth/otp/request", "{\"phone\":\"" + phone + "\"}", 200).get("devCode").asText();
    }

    String phoneLogin(String phone) throws Exception {
        return call(null, "POST", "/api/auth/otp/verify", "{\"phone\":\"" + phone + "\",\"code\":\"" + code(phone) + "\"}", 200)
                .get("token").asText();
    }

    @Test
    void desktopSignsInWithCodeAndIsListedAsLinked() throws Exception {
        String phone = phoneLogin("9800000003");
        JsonNode v = call(null, "POST", "/api/auth/otp/verify",
                "{\"phone\":\"9800000003\",\"code\":\"" + code("9800000003") + "\",\"client\":\"DESKTOP\"}", 200);
        String desk = v.get("token").asText();

        // Works straight against the API (no web proxy secret), unlike a browser token.
        assertTrue(call(desk, "GET", "/api/groups", null, 200).isArray());
        JsonNode me = call(desk, "GET", "/api/auth/me-session", null, 200);
        assertEquals("DESKTOP", me.get("kind").asText());
        assertEquals("Jhamgat Desktop on macOS", me.get("deviceName").asText());

        // Phone-only things stay on the phone.
        call(desk, "GET", "/api/auth/sessions", null, 403);
        call(desk, "POST", "/api/link/approve", "{\"qr\":\"x\"}", 403);

        // The phone's Linked devices screen (it lists kind WEB) shows the computer.
        JsonNode list = call(phone, "GET", "/api/auth/sessions", null, 200);
        JsonNode row = null;
        for (JsonNode s : list) if ("DESKTOP".equals(s.get("client").asText())) row = s;
        assertNotNull(row, list.toString());
        assertEquals("WEB", row.get("kind").asText());

        // Logging it out from the phone ends it.
        call(phone, "DELETE", "/api/auth/sessions/" + row.get("id").asLong(), null, 200);
        call(desk, "GET", "/api/groups", null, 401);
    }

    @Test
    void desktopCodeSignInNeedsAnAccountMadeOnThePhone() throws Exception {
        String newNumber = "9811" + (100000 + (int) (Math.random() * 899999));
        JsonNode err = call(null, "POST", "/api/auth/otp/verify",
                "{\"phone\":\"" + newNumber + "\",\"code\":\"" + code(newNumber) + "\",\"client\":\"DESKTOP\"}", 403);
        assertEquals("NO_ACCOUNT", err.get("code").asText());
    }

    @Test
    void desktopLinksByQrAndPhoneLogoutSignsItOut() throws Exception {
        String phone = phoneLogin("9800000004");
        // The browser endpoints still need the web server's secret; the desktop ones don't.
        call(null, "POST", "/api/link/start", null, 403);
        JsonNode start = call(null, "POST", "/api/link/desktop/start", null, 200);
        String poll = "{\"linkId\":\"" + start.get("linkId").asText() + "\",\"pollSecret\":\"" + start.get("pollSecret").asText() + "\"}";
        assertEquals("WAITING", call(null, "POST", "/api/link/desktop/poll", poll, 200).get("status").asText());

        String qr = "{\"qr\":\"" + start.get("qr").asText() + "\"}";
        assertEquals("Jhamgat Desktop on macOS", call(phone, "POST", "/api/link/inspect", qr, 200).get("browser").asText());
        call(phone, "POST", "/api/link/approve", qr, 200);

        JsonNode linked = call(null, "POST", "/api/link/desktop/poll", poll, 200);
        assertEquals("LINKED", linked.get("status").asText());
        assertFalse(linked.has("expiresAt"));
        String desk = linked.get("token").asText();
        assertEquals("EXPIRED", call(null, "POST", "/api/link/desktop/poll", poll, 200).get("status").asText());

        assertTrue(call(desk, "GET", "/api/groups", null, 200).isArray());
        call(desk, "GET", "/api/calls", null, 200); // Jhamgat Desktop makes and takes calls (0.4.0)
        call(desk, "POST", "/api/me/push-tokens", "{}", 403); // phone-only things stay phone-only

        // Logging out on the phone logs out what it linked.
        call(phone, "POST", "/api/auth/logout", null, 200);
        call(desk, "GET", "/api/groups", null, 401);
    }

    @Test
    void desktopLogoutEndsOnlyThatComputer() throws Exception {
        String phone = phoneLogin("9800000005");
        String desk = call(null, "POST", "/api/auth/otp/verify",
                "{\"phone\":\"9800000005\",\"code\":\"" + code("9800000005") + "\",\"client\":\"DESKTOP\"}", 200).get("token").asText();
        call(desk, "POST", "/api/auth/logout", null, 200);
        call(desk, "GET", "/api/groups", null, 401);
        assertTrue(call(phone, "GET", "/api/groups", null, 200).isArray());
    }

    @Test
    void windowsNameComesFromTheUserAgent() {
        assertEquals("Jhamgat Desktop on Windows", np.groupexpenses.auth.DeviceLinkServiceAccess.desktopName(WIN));
    }
}
