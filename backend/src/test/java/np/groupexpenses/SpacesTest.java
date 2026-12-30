package np.groupexpenses;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.AfterEach;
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

/** Spaces (channels + voice rooms), group-call rooms, and desktop sessions being allowed to call. */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles({"dev", "test"})
class SpacesTest {
    static final String MAC = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) JhamgatDesktop/0.4.0 Chrome/140.0 Electron/45.7.0 Safari/537.36";
    @Autowired MockMvc mvc;
    @Autowired ObjectMapper json;
    @Autowired np.groupexpenses.auth.OtpChallengeRepository challenges;

    @AfterEach
    void forgetCodes() { challenges.deleteAll(); }

    JsonNode call(String token, String method, String path, String body, int expect) throws Exception {
        var req = switch (method) {
            case "GET" -> get(path);
            case "DELETE" -> delete(path);
            case "PATCH" -> patch(path);
            case "PUT" -> put(path);
            default -> post(path);
        };
        req.header("User-Agent", body != null && body.contains("DESKTOP") ? MAC : "okhttp");
        if (token != null) req.header("Authorization", "Bearer " + token);
        if (body != null) req.contentType(MediaType.APPLICATION_JSON).content(body);
        MvcResult r = mvc.perform(req).andReturn();
        String text = r.getResponse().getContentAsString();
        assertEquals(expect, r.getResponse().getStatus(), method + " " + path + " -> " + text);
        return text.isEmpty() ? json.nullNode() : json.readTree(text);
    }

    String signIn(String phone, boolean desktop) throws Exception {
        challenges.deleteAll();
        String code = call(null, "POST", "/api/auth/otp/request", "{\"phone\":\"" + phone + "\"}", 200).get("devCode").asText();
        String extra = desktop ? ",\"client\":\"DESKTOP\"" : "";
        return call(null, "POST", "/api/auth/otp/verify", "{\"phone\":\"" + phone + "\",\"code\":\"" + code + "\"" + extra + "}", 200).get("token").asText();
    }

    JsonNode channel(JsonNode space, String kind) {
        for (JsonNode c : space.get("channels")) if (kind.equals(c.get("kind").asText())) return c;
        return null;
    }

    @Test
    void spacesChannelsAndVoiceRooms() throws Exception {
        String a = signIn("9800000001", false), b = signIn("9800000002", false);
        JsonNode s = call(a, "POST", "/api/spaces", "{\"name\":\"Trek crew\",\"emoji\":\"🏔️\",\"color\":\"#1f7a5a\"}", 200);
        long sid = s.get("id").asLong();
        assertEquals("OWNER", s.get("role").asText());
        assertEquals(2, s.get("channels").size(), "general + Lounge");
        long general = channel(s, "TEXT").get("groupId").asLong();
        long lounge = channel(s, "VOICE").get("groupId").asLong();
        String code = s.get("inviteCode").asText();

        // Channels stay out of the phone's chat list.
        for (JsonNode g : call(a, "GET", "/api/groups", null, 200)) assertNotEquals(general, g.get("id").asLong());

        call(a, "POST", "/api/groups/" + general + "/messages", "{\"body\":\"before b joined\"}", 200);
        // B can't see it before joining; preview by invite works.
        call(b, "GET", "/api/spaces/" + sid, null, 404);
        assertEquals("Trek crew", call(b, "GET", "/api/spaces/invite/" + code, null, 200).get("name").asText());
        JsonNode joined = call(b, "POST", "/api/spaces/join", "{\"code\":\"https://jhamgat.com/s/" + code.toLowerCase() + "\"}", 200);
        assertEquals("MEMBER", joined.get("role").asText());
        assertEquals(2, joined.get("memberCount").asInt());
        // The newcomer sees history, already read.
        JsonNode msgs = call(b, "GET", "/api/groups/" + general + "/messages", null, 200);
        boolean saw = false;
        for (JsonNode m : msgs) if ("before b joined".equals(m.path("body").asText())) saw = true;
        assertTrue(saw, "history visible to newcomers");
        assertEquals(0, channel(joined, "TEXT").get("unreadCount").asLong());

        // Members can't make channels; the owner can.
        call(b, "POST", "/api/spaces/" + sid + "/channels", "{\"name\":\"random\",\"kind\":\"TEXT\"}", 403);
        JsonNode made = call(a, "POST", "/api/spaces/" + sid + "/channels", "{\"name\":\"Photos & Videos!\",\"kind\":\"TEXT\"}", 200);
        assertEquals("photos-videos", made.get("channel").get("name").asText());
        long photos = made.get("channel").get("groupId").asLong();
        call(b, "POST", "/api/groups/" + photos + "/messages", "{\"body\":\"hi from b\"}", 200);
        JsonNode aView = call(a, "GET", "/api/spaces", null, 200);
        assertEquals(1, aView.get(0).get("unreadCount").asLong());

        // Voice room: both join, exchange an offer/answer, see each other, leave.
        JsonNode ja = call(a, "POST", "/api/rooms/" + lounge + "/join", "{}", 200);
        String sa = ja.get("sid").asText();
        assertTrue(ja.has("iceServers"));
        JsonNode jb = call(b, "POST", "/api/rooms/" + lounge + "/join", "{\"muted\":true}", 200);
        String sb = jb.get("sid").asText();
        assertEquals(2, jb.get("participants").size());
        long bId = jb.get("me").asLong(), aId = ja.get("me").asLong();
        call(b, "POST", "/api/rooms/" + lounge + "/signal", "{\"sid\":\"" + sb + "\",\"to\":" + aId + ",\"kind\":\"offer\",\"sdp\":\"v=0 fake\"}", 200);
        JsonNode pa = call(a, "GET", "/api/rooms/" + lounge + "/poll?sid=" + sa + "&since=0", null, 200);
        assertEquals(1, pa.get("signals").size());
        assertEquals(bId, pa.get("signals").get(0).get("from").asLong());
        call(a, "POST", "/api/rooms/" + lounge + "/signal", "{\"sid\":\"" + sa + "\",\"to\":" + bId + ",\"kind\":\"answer\",\"sdp\":\"v=0 ans\"}", 200);
        JsonNode pb = call(b, "GET", "/api/rooms/" + lounge + "/poll?sid=" + sb + "&since=0", null, 200);
        assertEquals("answer", pb.get("signals").get(0).get("kind").asText());
        call(a, "POST", "/api/rooms/" + lounge + "/state", "{\"sid\":\"" + sa + "\",\"screen\":true}", 200);
        JsonNode detail = call(b, "GET", "/api/spaces/" + sid, null, 200);
        assertEquals(2, channel(detail, "VOICE").get("participants").size());
        // A stale session id can't act.
        call(b, "POST", "/api/rooms/" + lounge + "/state", "{\"sid\":\"nope\",\"muted\":false}", 409);
        call(a, "POST", "/api/rooms/" + lounge + "/leave", "{\"sid\":\"" + sa + "\"}", 200);
        assertTrue(call(b, "GET", "/api/rooms/" + lounge + "/poll?sid=" + sb + "&since=0", null, 200).get("participants").size() == 1);

        // Text channels have no rooms; strangers can't join rooms.
        call(a, "POST", "/api/rooms/" + general + "/join", "{}", 400);
        String c = signIn("9800000003", false);
        call(c, "POST", "/api/rooms/" + lounge + "/join", "{}", 404);

        // Leaving the space drops B from every channel and room.
        call(b, "POST", "/api/spaces/" + sid + "/leave", null, 200);
        call(b, "GET", "/api/groups/" + general + "/messages", null, 404);
        // The owner can't delete the last text channel... but can delete the space.
        JsonNode now = call(a, "DELETE", "/api/spaces/" + sid + "/channels/" + made.get("channel").get("id").asLong(), null, 200);
        call(a, "DELETE", "/api/spaces/" + sid + "/channels/" + channel(now, "TEXT").get("id").asLong(), null, 400);
        call(a, "DELETE", "/api/spaces/" + sid, null, 200);
        assertEquals(0, call(a, "GET", "/api/spaces", null, 200).size());
    }

    @Test
    void groupCallRoomAndDesktopCalls() throws Exception {
        String a = signIn("9800000004", false), b = signIn("9800000005", false);
        long me = call(b, "GET", "/api/me", null, 200).get("id").asLong();
        long gid = call(a, "POST", "/api/groups", "{\"name\":\"Call room\",\"memberIds\":[" + me + "]}", 200).get("id").asLong();
        JsonNode ja = call(a, "POST", "/api/rooms/" + gid + "/join", "{\"video\":true}", 200);
        JsonNode active = call(b, "GET", "/api/rooms/active", null, 200);
        boolean found = false;
        for (JsonNode r : active) if (r.get("groupId").asLong() == gid) found = true;
        assertTrue(found, "a group call shows up for other members");
        call(a, "POST", "/api/rooms/" + gid + "/leave", "{\"sid\":\"" + ja.get("sid").asText() + "\"}", 200);
        boolean note = false;
        for (JsonNode m : call(b, "GET", "/api/groups/" + gid + "/messages", null, 200)) if (m.path("body").asText().startsWith("📞 Call ended")) note = true;
        assertTrue(note, "call ended note");

        // Archive just for me: B's list shows it archived, A's doesn't.
        call(b, "POST", "/api/groups/" + gid + "/archive-for-me", "{\"value\":true}", 200);
        JsonNode mine = null, theirs = null;
        for (JsonNode g : call(b, "GET", "/api/groups", null, 200)) if (g.get("id").asLong() == gid) mine = g;
        for (JsonNode g : call(a, "GET", "/api/groups", null, 200)) if (g.get("id").asLong() == gid) theirs = g;
        assertTrue(mine.get("archivedByMe").asBoolean());
        assertFalse(mine.get("archived").asBoolean());
        assertFalse(theirs.get("archivedByMe").asBoolean());
        call(b, "POST", "/api/groups/" + gid + "/archive-for-me", "{\"value\":false}", 200);

        // Jhamgat Desktop asks which versions are current, signed out too.
        JsonNode dv = call(null, "GET", "/api/app/desktop", null, 200);
        assertEquals("0.0.0", dv.get("minVersion").asText());
        assertTrue(dv.get("downloads").get("windows").asText().startsWith("https://jhamgat.com/download/"));

        // Profile status: set with a time limit, others see it on my profile, clearing removes it.
        JsonNode st = call(b, "PUT", "/api/me/status", "{\"text\":\"At the movies\",\"emoji\":\"🎬\",\"hours\":4}", 200);
        assertEquals("At the movies", st.get("status").get("text").asText());
        JsonNode bId = call(b, "GET", "/api/me", null, 200).get("id");
        JsonNode seen = call(a, "GET", "/api/people/" + bId.asLong(), null, 200);
        assertEquals("🎬", seen.get("status").get("emoji").asText());
        assertTrue(seen.get("status").hasNonNull("until"));
        call(b, "PUT", "/api/me/status", "{\"text\":\"x\",\"emoji\":\"abc\"}", 400);
        call(b, "PUT", "/api/me/status", "{\"text\":\"\"}", 200);
        assertTrue(call(a, "GET", "/api/people/" + bId.asLong(), null, 200).get("status").isNull());

        // A computer signed in with Jhamgat Desktop may call; a browser (web) session still can't.
        String desk = signIn("9800000004", true);
        call(desk, "GET", "/api/calls/ice", null, 200);
        call(desk, "GET", "/api/calls/incoming", null, 200);
        call(desk, "GET", "/api/gifs/config", null, 200);
    }
}
