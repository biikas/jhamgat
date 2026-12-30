package np.groupexpenses;

import com.fasterxml.jackson.databind.JsonNode;
import org.junit.jupiter.api.Test;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.ActiveProfiles;

import static org.junit.jupiter.api.Assertions.*;

/** Quick match with strangers, game talk, the daily challenge, daily tokens and "rated". */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles({"dev", "test"})
class XmasReleaseTest {
    @org.springframework.beans.factory.annotation.Autowired org.springframework.test.web.servlet.MockMvc mvc;
    @org.springframework.beans.factory.annotation.Autowired com.fasterxml.jackson.databind.ObjectMapper json;
    @org.springframework.beans.factory.annotation.Autowired np.groupexpenses.auth.OtpChallengeRepository challenges;

    JsonNode call(String token, String method, String path, String body, int expect) throws Exception {
        var req = switch (method) {
            case "GET" -> org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get(path);
            case "DELETE" -> org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete(path);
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
    void quickMatchPairsStrangersWhoCanOnlyUsePhrases() throws Exception {
        String a = signIn("9800000041"), b = signIn("9800000042"), c = signIn("9800000043");
        String join = "{\"kind\":\"CHESS\",\"config\":{\"clock\":0},\"state\":{\"fen\":\"start\"}}";
        assertFalse(call(a, "POST", "/api/match", join, 200).get("matched").asBoolean());
        JsonNode m = call(b, "POST", "/api/match", join, 200);
        assertTrue(m.get("matched").asBoolean());
        JsonNode game = m.get("game");
        long id = game.get("id").asLong();
        assertTrue(game.get("publicMatch").asBoolean());
        assertEquals("ACTIVE", game.get("status").asText());
        assertEquals("start", game.get("state").get("fen").asText());
        assertTrue(game.get("groupId").isNull());

        // The one who waited gets the game on their next wait.
        var waited = mvc.perform(org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get("/api/match/wait")
                .header("User-Agent", "okhttp").header("Authorization", "Bearer " + a)).andReturn();
        JsonNode w = json.readTree(waited.getResponse().getContentAsString().isEmpty()
                ? json.writeValueAsString(waited.getAsyncResult()) : waited.getResponse().getContentAsString());
        assertTrue(w.get("matched").asBoolean(), w.toString());
        assertEquals(id, w.get("game").get("id").asLong());

        // Only the two players can see it.
        call(c, "GET", "/api/games/" + id, null, 404);
        call(a, "GET", "/api/games/" + id, null, 200);

        // Strangers: phrases and reactions only.
        call(a, "POST", "/api/games/" + id + "/say", "{\"text\":\"call me on 98...\"}", 400);
        call(a, "POST", "/api/games/" + id + "/say", "{\"text\":\"Good luck!\"}", 200);
        Thread.sleep(750);
        JsonNode v = call(b, "POST", "/api/games/" + id + "/say", "{\"emoji\":\"🔥\"}", 200);
        assertEquals(2, v.get("talk").size());
        call(b, "POST", "/api/games/" + id + "/say", "{\"emoji\":\"💩\"}", 400);

        // A finished match gives points but posts in no chat.
        call(a, "POST", "/api/games/" + id + "/move", "{\"version\":" + v.get("version").asLong() + ",\"state\":{\"fen\":\"end\"},\"done\":true,\"winners\":[0]}", 200);

        // Leaving the queue.
        assertFalse(call(c, "POST", "/api/match", join, 200).get("matched").asBoolean());
        call(c, "DELETE", "/api/match", null, 200);
        assertEquals(0, call(a, "GET", "/api/match/stats", null, 200).get("CHESS").asInt());
    }

    @Test
    void dailyChallengeRanksAndTokensRunOut() throws Exception {
        String a = signIn("9800000044"), b = signIn("9800000045");
        JsonNode d = call(a, "GET", "/api/daily", null, 200);
        int puzzle = d.get("AKSHAR").get("puzzle").asInt();
        assertTrue(puzzle >= 1 && puzzle <= 1270);
        assertEquals(puzzle, call(b, "GET", "/api/daily", null, 200).get("AKSHAR").get("puzzle").asInt());

        JsonNode ra = call(a, "POST", "/api/daily/AKSHAR", "{\"hints\":2,\"seconds\":90}", 200);
        assertEquals(1, ra.get("rank").asInt());
        assertEquals(1, ra.get("streak").asInt());
        JsonNode rb = call(b, "POST", "/api/daily/AKSHAR", "{\"hints\":0,\"seconds\":200}", 200);
        assertEquals(1, rb.get("rank").asInt());
        // a's first result stays; a second try doesn't count.
        JsonNode again = call(a, "POST", "/api/daily/AKSHAR", "{\"hints\":0,\"seconds\":10}", 200);
        assertEquals(2, again.get("rank").asInt());
        assertEquals(2, again.get("hints").asInt());
        assertTrue(again.get("players").asInt() >= 2);
        assertEquals(2, again.get("top").size());

        assertEquals(5, call(a, "GET", "/api/games/tokens", null, 200).get("SEEDHI").get("left").asInt());
        for (int i = 4; i >= 0; i--) assertEquals(i, call(a, "POST", "/api/games/tokens/SEEDHI/use", null, 200).get("left").asInt());
        call(a, "POST", "/api/games/tokens/SEEDHI/use", null, 409);
        assertEquals(5, call(b, "GET", "/api/games/tokens", null, 200).get("SEEDHI").get("left").asInt());
        // Sudoku has its own 5 plays and its own daily puzzle.
        assertEquals(5, call(a, "GET", "/api/games/tokens", null, 200).get("SUDOKU").get("left").asInt());
        assertEquals(4, call(a, "POST", "/api/games/tokens/SUDOKU/use", null, 200).get("left").asInt());
        int sp = call(a, "GET", "/api/daily", null, 200).get("SUDOKU").get("puzzle").asInt();
        assertTrue(sp >= 1 && sp <= 200);
        assertEquals(1, call(a, "POST", "/api/daily/SUDOKU", "{\"hints\":0,\"seconds\":300}", 200).get("rank").asInt());
    }

    @Test
    void ratedIsRememberedOnTheAccount() throws Exception {
        String a = signIn("9800000046");
        assertFalse(call(a, "GET", "/api/me", null, 200).get("rated").asBoolean());
        call(a, "POST", "/api/me/rated", null, 200);
        assertTrue(call(a, "GET", "/api/me", null, 200).get("rated").asBoolean());
    }

    @org.springframework.beans.factory.annotation.Autowired np.groupexpenses.assistant.AssistantService assistant;

    @Test
    void assistantToolsSeeOnlyYourOwnMoneyAndPlans() throws Exception {
        String a = signIn("9800000051"), b = signIn("9800000052");
        long aId = call(a, "GET", "/api/me", null, 200).get("id").asLong();
        long bId = call(b, "GET", "/api/me", null, 200).get("id").asLong();
        long g = call(a, "POST", "/api/groups", "{\"name\":\"Tea gang\",\"groupType\":\"FRIENDS\",\"memberIds\":[" + bId + "]}", 200).get("id").asLong();
        call(a, "POST", "/api/expenses", "{\"clientRequestId\":\"as-1\",\"groupId\":" + g + ",\"title\":\"Chiya and samosa\",\"category\":\"FOOD\","
                + "\"totalMinor\":60050,\"payerId\":" + aId + ",\"splitMode\":\"EQUAL\",\"shares\":[{\"userId\":" + aId + "},{\"userId\":" + bId + "}]}", 200);

        String owedToA = assistant.runTool(aId, "shared_balances", java.util.Map.of());
        assertTrue(owedToA.contains("owes them NPR 300.25"), owedToA);
        String bOwes = assistant.runTool(bId, "shared_balances", java.util.Map.of());
        assertTrue(bOwes.contains("they owe") && bOwes.contains("NPR 300.25"), bOwes);

        assertTrue(assistant.runTool(bId, "spending_summary", java.util.Map.of()).contains("haven't started My Money"));
        String logged = assistant.runTool(bId, "log_spending", java.util.Map.of("amount", 250, "category", "FOOD", "note", "momo"));
        assertTrue(logged.contains("NPR 250") && logged.contains("switched on"), logged);
        assistant.runTool(bId, "log_spending", java.util.Map.of("amount", "1,200", "category", "TRANSPORT"));
        String sum = assistant.runTool(bId, "spending_summary", java.util.Map.of());
        assertTrue(sum.contains("food: NPR 250") && sum.contains("transport: NPR 1,200"), sum);
        // Another person's My Money is untouched.
        assertFalse(call(a, "GET", "/api/me/money", null, 200).get("enabled").asBoolean());
        assertThrows(np.groupexpenses.common.ApiException.class, () -> assistant.runTool(bId, "log_spending", java.util.Map.of("amount", -5, "category", "FOOD")));

        assertEquals("No upcoming plans in their groups.", assistant.runTool(aId, "upcoming_plans", java.util.Map.of()));
    }

    @Test
    void dashboardShowsOnlyPlansThatHaveNotPassed() throws Exception {
        String a = signIn("9800000053");
        long g = call(a, "POST", "/api/groups", "{\"name\":\"Plans\"}", 200).get("id").asLong();
        java.time.Instant now = java.time.Instant.now();
        String past = now.minus(java.time.Duration.ofDays(2)).toString(), soon = now.plus(java.time.Duration.ofDays(1)).toString();
        call(a, "POST", "/api/groups/" + g + "/outings", "{\"title\":\"Last week trek\",\"startAt\":\"" + past + "\"}", 200);
        call(a, "POST", "/api/groups/" + g + "/outings", "{\"title\":\"Tomorrow momo\",\"startAt\":\"" + soon + "\"}", 200);
        // Started two days ago but runs until tomorrow: still on.
        call(a, "POST", "/api/groups/" + g + "/outings", "{\"title\":\"Long trip\",\"startAt\":\"" + past + "\",\"endAt\":\"" + soon + "\"}", 200);
        JsonNode plans = call(a, "GET", "/api/home", null, 200).get("plans");
        java.util.List<String> titles = new java.util.ArrayList<>();
        plans.forEach(p -> titles.add(p.get("title").asText()));
        assertTrue(titles.contains("Tomorrow momo"), titles.toString());
        assertTrue(titles.contains("Long trip"), titles.toString());
        assertFalse(titles.contains("Last week trek"), titles.toString());
    }
}
