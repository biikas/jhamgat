package np.groupexpenses;

import com.fasterxml.jackson.databind.JsonNode;
import org.junit.jupiter.api.Test;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.ActiveProfiles;

import static org.junit.jupiter.api.Assertions.*;

/** Trips: day-by-day schedule and packing list, shared inside the plan's group only. */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles({"dev", "test"})
class TripTest {
    @org.springframework.beans.factory.annotation.Autowired org.springframework.test.web.servlet.MockMvc mvc;
    @org.springframework.beans.factory.annotation.Autowired com.fasterxml.jackson.databind.ObjectMapper json;
    @org.springframework.beans.factory.annotation.Autowired np.groupexpenses.auth.OtpChallengeRepository challenges;

    JsonNode call(String token, String method, String path, String body, int expect) throws Exception {
        var req = switch (method) {
            case "GET" -> org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get(path);
            case "DELETE" -> org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete(path);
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

    String signIn(String phone) throws Exception {
        challenges.deleteAll();
        String code = call(null, "POST", "/api/auth/otp/request", "{\"phone\":\"" + phone + "\"}", 200).get("devCode").asText();
        return call(null, "POST", "/api/auth/otp/verify", "{\"phone\":\"" + phone + "\",\"code\":\"" + code + "\"}", 200).get("token").asText();
    }

    @Test
    void groupSharesTheScheduleAndPackingListOutsidersSeeNothing() throws Exception {
        String a = signIn("9800000061"), outsider = signIn("9800000062");
        long g = call(a, "POST", "/api/groups", "{\"name\":\"Pokhara crew\"}", 200).get("id").asLong();
        String start = java.time.Instant.now().plus(java.time.Duration.ofDays(3)).toString(), end = java.time.Instant.now().plus(java.time.Duration.ofDays(5)).toString();
        long trip = call(a, "POST", "/api/groups/" + g + "/outings", "{\"title\":\"Pokhara\",\"activityType\":\"TRIP\",\"startAt\":\"" + start + "\",\"endAt\":\"" + end + "\"}", 200).get("id").asLong();

        JsonNode added = call(a, "POST", "/api/outings/" + trip + "/items", """
            {"items":[{"kind":"PLAN","dayNo":1,"timeText":"6:30","title":"Bus from Kalanki"},
                      {"kind":"PLAN","dayNo":2,"title":"Sarangkot sunrise"},
                      {"kind":"PACK","title":"Power bank","timeText":"ignored"},
                      {"kind":"PACK","title":"   "}]}""", 200);
        assertEquals(3, added.size());
        assertEquals("6:30", added.get(0).get("timeText").asText());
        assertTrue(added.get(2).get("timeText").isNull());
        assertTrue(added.get(2).get("dayNo").isNull());

        long pack = added.get(2).get("id").asLong();
        JsonNode ticked = call(a, "PATCH", "/api/trip-items/" + pack, "{\"done\":true}", 200);
        assertTrue(ticked.get("done").asBoolean());

        // Not in the group: the trip and its lists don't exist for them.
        call(outsider, "GET", "/api/outings/" + trip + "/items", null, 404);
        call(outsider, "PATCH", "/api/trip-items/" + pack, "{\"done\":false}", 404);
        call(outsider, "DELETE", "/api/trip-items/" + pack, null, 404);

        call(a, "DELETE", "/api/trip-items/" + pack, null, 200);
        assertEquals(2, call(a, "GET", "/api/outings/" + trip + "/items", null, 200).size());
    }

    @Test
    void searchFindsWordsInYourChatsOnly() throws Exception {
        String a = signIn("9800000063"), outsider = signIn("9800000064");
        long g = call(a, "POST", "/api/groups", "{\"name\":\"Search crew\"}", 200).get("id").asLong();
        call(a, "POST", "/api/groups/" + g + "/messages", "{\"body\":\"Momo at Bhaktapur 100% sure\",\"clientId\":\"s1\"}", 200);
        call(a, "POST", "/api/groups/" + g + "/messages", "{\"body\":\"Bus at 7\",\"clientId\":\"s2\"}", 200);
        JsonNode found = call(a, "GET", "/api/groups/" + g + "/messages/search?q=MOMO", null, 200);
        assertEquals(1, found.size());
        assertEquals(1, call(a, "GET", "/api/groups/" + g + "/messages/search?q=bhaktapur", null, 200).size());
        assertEquals(0, call(a, "GET", "/api/groups/" + g + "/messages/search?q=pokhara", null, 200).size());
        call(outsider, "GET", "/api/groups/" + g + "/messages/search?q=momo", null, 404);
    }
}
