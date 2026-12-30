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

import java.util.ArrayList;
import java.util.List;

import static org.junit.jupiter.api.Assertions.*;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;

/** Scrolling up through a long chat: beforeId pages back 50 at a time, in order, with nothing skipped. */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles({"dev", "test"})
class ChatHistoryTest {
    @Autowired MockMvc mvc;
    @Autowired ObjectMapper json;
    @Autowired np.groupexpenses.auth.OtpChallengeRepository challenges;

    @AfterEach
    void forgetCodes() { challenges.deleteAll(); }

    JsonNode call(String token, String method, String path, String body, int expect) throws Exception {
        var req = "GET".equals(method) ? get(path) : post(path);
        if (token != null) req.header("Authorization", "Bearer " + token);
        if (body != null) req.contentType(MediaType.APPLICATION_JSON).content(body);
        MvcResult r = mvc.perform(req).andReturn();
        assertEquals(expect, r.getResponse().getStatus(), path + " -> " + r.getResponse().getContentAsString());
        String t = r.getResponse().getContentAsString();
        return t.isEmpty() ? json.nullNode() : json.readTree(t);
    }

    @Test
    void olderMessagesPageBackwards() throws Exception {
        challenges.deleteAll();
        String code = call(null, "POST", "/api/auth/otp/request", "{\"phone\":\"9800000001\"}", 200).get("devCode").asText();
        String t = call(null, "POST", "/api/auth/otp/verify", "{\"phone\":\"9800000001\",\"code\":\"" + code + "\"}", 200).get("token").asText();
        long gid = call(t, "POST", "/api/groups", "{\"name\":\"History test\",\"memberIds\":[]}", 200).get("id").asLong();
        for (int i = 1; i <= 130; i++) call(t, "POST", "/api/groups/" + gid + "/messages", "{\"body\":\"m" + i + "\"}", 200);

        JsonNode latest = call(t, "GET", "/api/groups/" + gid + "/messages", null, 200);
        assertEquals(100, latest.size());
        List<Long> seen = new ArrayList<>();
        latest.forEach(m -> seen.add(0, m.get("id").asLong()));
        long oldest = latest.get(0).get("id").asLong();
        while (true) {
            JsonNode older = call(t, "GET", "/api/groups/" + gid + "/messages?beforeId=" + oldest, null, 200);
            if (older.isEmpty()) break;
            assertTrue(older.size() <= 50);
            for (int i = 1; i < older.size(); i++) assertTrue(older.get(i - 1).get("id").asLong() < older.get(i).get("id").asLong(), "oldest first");
            assertTrue(older.get(older.size() - 1).get("id").asLong() < oldest);
            older.forEach(m -> seen.add(m.get("id").asLong()));
            oldest = older.get(0).get("id").asLong();
        }
        long texts = seen.stream().distinct().count();
        assertEquals(seen.size(), texts, "no duplicates");
        assertTrue(texts >= 130, "every message reachable, got " + texts);
    }
}
