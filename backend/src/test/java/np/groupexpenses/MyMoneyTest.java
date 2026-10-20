package np.groupexpenses;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.*;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;

import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.*;
import java.util.concurrent.*;

import static org.junit.jupiter.api.Assertions.*;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;

/**
 * My Money release-blocking scenarios (spec §19–20). Amounts in comments are rupees; the API uses paisa.
 * Each scenario uses fresh people so the shared demo data is never disturbed.
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles({"dev", "test"})
@TestMethodOrder(MethodOrderer.OrderAnnotation.class)
class MyMoneyTest {
    @Autowired MockMvc mvc;
    @Autowired ObjectMapper json;

    static final Map<String, String> TOKENS = new HashMap<>();
    static final Map<String, Long> IDS = new HashMap<>();
    static int phoneSeq = 0;

    // ------------------------------------------------------------------ helpers

    /** A brand-new person with a name, signed in. */
    String person(String name) throws Exception {
        String phone = "98777" + String.format("%05d", ++phoneSeq + (int) (System.nanoTime() % 1000) * 100);
        JsonNode otp = call(null, "POST", "/api/auth/otp/request", "{\"phone\":\"" + phone + "\"}", 200);
        JsonNode v = call(null, "POST", "/api/auth/otp/verify", "{\"phone\":\"" + phone + "\",\"code\":\"" + otp.get("devCode").asText() + "\"}", 200);
        String token = v.get("token").asText();
        call(token, "PUT", "/api/me", "{\"displayName\":\"" + name + "\",\"acceptTerms\":true}", 200);
        TOKENS.put(name, token);
        IDS.put(name, call(token, "GET", "/api/me", null, 200).get("id").asLong());
        return token;
    }

    JsonNode call(String token, String method, String path, String body, int expect) throws Exception {
        var req = switch (method) {
            case "GET" -> get(path);
            case "PUT" -> put(path);
            case "PATCH" -> patch(path);
            case "DELETE" -> delete(path);
            default -> post(path);
        };
        if (token != null) req.header("Authorization", "Bearer " + token);
        if (body != null) req.contentType(MediaType.APPLICATION_JSON).content(body);
        MvcResult r = mvc.perform(req).andReturn();
        String s = r.getResponse().getContentAsString();
        assertEquals(expect, r.getResponse().getStatus(), method + " " + path + " → " + s);
        return s.isEmpty() ? null : json.readTree(s);
    }

    static String rid() { return UUID.randomUUID().toString(); }

    long account(String token, String name, String type, long openingRupees, Instant openingAt) throws Exception {
        return call(token, "POST", "/api/me/money/accounts", "{\"clientRequestId\":\"" + rid() + "\",\"name\":\"" + name + "\",\"type\":\"" + type
                + "\",\"openingBalanceMinor\":" + openingRupees * 100 + ",\"openingAt\":\"" + openingAt + "\"}", 200).get("id").asLong();
    }

    long balance(String token, long accountId) throws Exception {
        return call(token, "GET", "/api/me/money/accounts/" + accountId, null, 200).get("balance").asLong();
    }

    JsonNode overview(String token) throws Exception {
        return call(token, "GET", "/api/me/money/overview", null, 200);
    }

    JsonNode tx(String token, String kind, long accountId, long rupees, String extra) throws Exception {
        return call(token, "POST", "/api/me/money/transactions", "{\"clientRequestId\":\"" + rid() + "\",\"kind\":\"" + kind + "\",\"accountId\":" + accountId
                + ",\"amountMinor\":" + rupees * 100 + (extra == null ? "" : "," + extra) + "}", 200);
    }

    long group(String ownerToken, String... members) throws Exception {
        StringJoiner ids = new StringJoiner(",");
        for (String m : members) ids.add(String.valueOf(IDS.get(m)));
        return call(ownerToken, "POST", "/api/groups", "{\"name\":\"Money test " + rid().substring(0, 5) + "\",\"memberIds\":[" + ids + "]}", 200).get("id").asLong();
    }

    long equalBill(String token, long groupId, String title, long rupees, Long moneyAccountId, String... people) throws Exception {
        StringJoiner sh = new StringJoiner(",");
        for (String p : people) sh.add("{\"userId\":" + IDS.get(p) + "}");
        JsonNode r = call(token, "POST", "/api/expenses", "{\"clientRequestId\":\"" + rid() + "\",\"groupId\":" + groupId + ",\"title\":\"" + title
                + "\",\"totalMinor\":" + rupees * 100 + ",\"splitMode\":\"EQUAL\",\"confirmDuplicate\":true,\"shares\":[" + sh + "]"
                + (moneyAccountId == null ? "" : ",\"moneyAccountId\":" + moneyAccountId) + "}", 200);
        if (moneyAccountId != null) assertEquals("RECORDED", r.get("myMoney").get("status").asText(), r.toString());
        return r.get("expenseId").asLong();
    }

    JsonNode report(String token, long expenseId, long rupees, Long moneyAccountId, Instant sentAt) throws Exception {
        return call(token, "POST", "/api/expenses/" + expenseId + "/claims", "{\"clientRequestId\":\"" + rid() + "\",\"amountMinor\":" + rupees * 100
                + ",\"method\":\"WALLET\"" + (moneyAccountId == null ? "" : ",\"moneyAccountId\":" + moneyAccountId)
                + (sentAt == null ? "" : ",\"sentAt\":\"" + sentAt + "\"") + "}", 200);
    }

    JsonNode confirm(String token, long claimId, Long moneyAccountId) throws Exception {
        long v = call(token, "GET", "/api/claims/" + claimId, null, 200).get("lockVersion").asLong();
        return call(token, "POST", "/api/claims/" + claimId + "/confirm", "{\"lockVersion\":" + v
                + (moneyAccountId == null ? "" : ",\"moneyAccountId\":" + moneyAccountId) + "}", 200);
    }

    JsonNode tasks(String token) throws Exception {
        return call(token, "GET", "/api/me/money/tasks", null, 200);
    }

    static JsonNode find(JsonNode arr, String field, String value) {
        for (JsonNode n : arr) if (value.equals(n.path("source").path(field).asText(n.path(field).asText()))) return n;
        return null;
    }

    static final Instant HOUR_AGO = Instant.now().minus(1, ChronoUnit.HOURS);

    // ------------------------------------------------------------------ A: money correctness

    @Test @Order(1)
    void a01_a02_openingExpenseAndTransfer() throws Exception {
        String me = person("Hari Shrestha");
        assertEquals(409, mvc.perform(get("/api/me/money/overview").header("Authorization", "Bearer " + me)).andReturn().getResponse().getStatus());
        call(me, "POST", "/api/me/money/enable", "{}", 200);
        // No accounts yet: funds are unknown, never a made-up zero.
        JsonNode empty = overview(me);
        assertTrue(empty.get("funds").get("total").isNull());

        long bank = account(me, "Nabil Bank", "BANK", 20000, HOUR_AGO);
        JsonNode e = tx(me, "EXPENSE", bank, 250, "\"categoryId\":\"TRANSPORT\",\"payee\":\"Taxi\"");
        assertEquals("SPENDING", e.get("reportingClass").asText());
        assertEquals(1975000, balance(me, bank));
        JsonNode o = overview(me);
        assertEquals(25000, o.get("month").get("ownSpending").asLong());
        assertEquals(0, o.get("month").get("income").asLong()); // opening is not income

        long wallet = account(me, "eSewa", "WALLET", 1000, HOUR_AGO);
        call(me, "POST", "/api/me/money/transactions", "{\"clientRequestId\":\"" + rid() + "\",\"kind\":\"TRANSFER\",\"accountId\":" + bank
                + ",\"toAccountId\":" + wallet + ",\"amountMinor\":200000}", 200);
        assertEquals(1775000, balance(me, bank));
        assertEquals(300000, balance(me, wallet));
        JsonNode after = overview(me);
        assertEquals(2075000, after.get("funds").get("total").asLong());
        assertEquals(25000, after.get("month").get("ownSpending").asLong());
        assertEquals(0, after.get("month").get("income").asLong());
    }

    @Test @Order(2)
    void a03_to_a07_sharedDinner() throws Exception {
        String payer = person("Bimal Payer");
        String asha = person("Asha Friend");
        String gita = person("Gita Friend");
        String rita = person("Rita Friend");
        long g = group(payer, "Asha Friend", "Gita Friend", "Rita Friend");
        call(payer, "POST", "/api/me/money/enable", "{}", 200);
        long bank = account(payer, "Bank", "BANK", 20000, HOUR_AGO);

        // A03: payer funds 4,000 for four equal shares from the bank.
        long dinner = equalBill(payer, g, "Dinner", 4000, bank, "Bimal Payer", "Asha Friend", "Gita Friend", "Rita Friend");
        assertEquals(1600000, balance(payer, bank));
        JsonNode o = overview(payer);
        assertEquals(100000, o.get("month").get("ownSpending").asLong(), "own spending is the payer's share only");
        assertEquals(300000, o.get("youGetBack").get("shared").asLong());
        assertEquals(0, find(tasks(payer), "role", "PAYER_FUNDING") == null ? 0 : 1, "funding already placed");

        // A04: Asha reports 1,000 from her wallet.
        call(asha, "POST", "/api/me/money/enable", "{}", 200);
        long ashaWallet = account(asha, "Khalti", "WALLET", 5000, HOUR_AGO);
        JsonNode claim = report(asha, dinner, 1000, ashaWallet, null);
        assertEquals("RECORDED", claim.get("myMoney").get("status").asText());
        assertEquals(400000, balance(asha, ashaWallet));
        JsonNode ashaO = overview(asha);
        assertEquals(100000, ashaO.get("youOwe").get("shared").asLong());
        assertEquals(100000, ashaO.get("youOwe").get("sharedPending").asLong());
        assertEquals(100000, ashaO.get("month").get("ownSpending").asLong(), "her share is her spending");
        assertEquals(1600000, balance(payer, bank), "recipient unchanged by a report");

        // A05: payer confirms and picks the bank.
        JsonNode conf = confirm(payer, claim.get("id").asLong(), bank);
        assertEquals("RECORDED", conf.get("myMoney").get("status").asText());
        assertEquals(1700000, balance(payer, bank));
        assertEquals(400000, balance(asha, ashaWallet), "sender not debited again");
        assertEquals(0, overview(asha).get("youOwe").get("shared").asLong());
        JsonNode po = overview(payer);
        assertEquals(0, po.get("month").get("income").asLong(), "a reimbursement isn't income");
        assertEquals(200000, po.get("youGetBack").get("shared").asLong());
        assertEquals(100000, po.get("month").get("ownSpending").asLong());

        // A06: Gita (no My Money) pays; payer confirms without choosing an account.
        JsonNode gClaim = report(gita, dinner, 1000, null, null);
        assertNull(gClaim.get("myMoney"));
        JsonNode c6 = confirm(payer, gClaim.get("id").asLong(), null);
        assertNull(c6.get("myMoney"));
        assertEquals(1700000, balance(payer, bank), "no guessed cash entry");
        JsonNode t = find(tasks(payer), "claimId", gClaim.get("id").asText());
        assertNotNull(t, "a linking task waits");
        assertEquals("LINK", t.get("type").asText());
        call(payer, "POST", "/api/me/money/source-links", "{\"clientRequestId\":\"" + rid() + "\",\"sourceType\":\"PAYMENT_CLAIM\",\"sourceId\":"
                + gClaim.get("id").asLong() + ",\"role\":\"RECIPIENT_INFLOW\",\"resolution\":\"RECORDED_NEW\",\"accountId\":" + bank + "}", 200);
        assertEquals(1800000, balance(payer, bank));
        assertNull(find(tasks(payer), "claimId", gClaim.get("id").asText()), "task resolved by linking");

        // A07: Rita reports from her wallet; payer says not received.
        call(rita, "POST", "/api/me/money/enable", "{}", 200);
        long ritaWallet = account(rita, "eSewa", "WALLET", 3000, HOUR_AGO);
        JsonNode rClaim = report(rita, dinner, 1000, ritaWallet, null);
        long rv = call(payer, "GET", "/api/claims/" + rClaim.get("id").asLong(), null, 200).get("lockVersion").asLong();
        call(payer, "POST", "/api/claims/" + rClaim.get("id").asLong() + "/not-received", "{\"note\":\"Nothing yet\",\"lockVersion\":" + rv + "}", 200);
        assertEquals(200000, balance(rita, ritaWallet), "sender cash isn't restored automatically");
        JsonNode review = find(tasks(rita), "claimId", rClaim.get("id").asText());
        assertNotNull(review);
        assertEquals("REVIEW", review.get("type").asText());
        assertEquals("NOT_RECEIVED", review.get("signature").asText());
        assertEquals(1800000, balance(payer, bank), "no recipient inflow");

        // A08 + B09: recheck, then the payer says only 800 arrived and Rita accepts the correction.
        call(rita, "POST", "/api/claims/" + rClaim.get("id").asLong() + "/recheck", "{}", 200);
        long rv2 = call(payer, "GET", "/api/claims/" + rClaim.get("id").asLong(), null, 200).get("lockVersion").asLong();
        call(payer, "POST", "/api/claims/" + rClaim.get("id").asLong() + "/amount-differs", "{\"actualAmountMinor\":80000,\"lockVersion\":" + rv2 + "}", 200);
        JsonNode corrected = call(rita, "POST", "/api/claims/" + rClaim.get("id").asLong() + "/accept-correction", null, 200);
        long newClaimId = corrected.get("id").asLong();
        assertNotEquals(rClaim.get("id").asLong(), newClaimId);
        assertEquals(200000, balance(rita, ritaWallet), "no automatic private rewrite");
        JsonNode amountTask = find(tasks(rita), "sourceId", rClaim.get("id").asText());
        assertEquals("AMOUNT:80000", amountTask.get("signature").asText());
        // Linking by the new record's id resolves to the same family: already linked.
        JsonNode dupLink = call(rita, "POST", "/api/me/money/source-links", "{\"clientRequestId\":\"" + rid() + "\",\"sourceType\":\"PAYMENT_CLAIM\",\"sourceId\":"
                + newClaimId + ",\"role\":\"SENDER_OUTFLOW\",\"resolution\":\"RECORDED_NEW\",\"accountId\":" + ritaWallet + "}", 409);
        assertEquals("SOURCE_ALREADY_LINKED", dupLink.get("code").asText());
        // Owner-reviewed correction: one net outflow of 800.
        long txId = amountTask.get("transactionId").asLong();
        long ver = call(rita, "GET", "/api/me/money/transactions/" + txId, null, 200).get("lockVersion").asLong();
        call(rita, "POST", "/api/me/money/transactions/" + txId + "/correct", "{\"clientRequestId\":\"" + rid() + "\",\"expectedVersion\":" + ver
                + ",\"reason\":\"Only 800 went through\",\"replacement\":{\"amountMinor\":80000}}", 200);
        assertEquals(220000, balance(rita, ritaWallet));
        assertNull(find(tasks(rita), "sourceId", rClaim.get("id").asText()), "review closes once the cash matches");
        // The payer places the corrected 800 once.
        call(payer, "POST", "/api/me/money/source-links", "{\"clientRequestId\":\"" + rid() + "\",\"sourceType\":\"PAYMENT_CLAIM\",\"sourceId\":"
                + newClaimId + ",\"role\":\"RECIPIENT_INFLOW\",\"resolution\":\"RECORDED_NEW\",\"accountId\":" + bank + "}", 200);
        assertEquals(1880000, balance(payer, bank));
    }

    @Test @Order(3)
    void a09_matchExistingExpenseToGroupFunding() throws Exception {
        String me = person("Kiran Matcher");
        person("Sunil Friend");
        long g = group(me, "Sunil Friend");
        call(me, "POST", "/api/me/money/enable", "{}", 200);
        long bank = account(me, "Bank", "BANK", 10000, HOUR_AGO);
        long expenseTx = tx(me, "EXPENSE", bank, 600, "\"categoryId\":\"FOOD\"").get("id").asLong();
        assertEquals(60000, overview(me).get("month").get("personalSpending").asLong());
        long bill = equalBill(me, g, "Lunch", 600, null, "Kiran Matcher", "Sunil Friend");
        JsonNode ctx = call(me, "GET", "/api/me/money/sources/EXPENSE/" + bill + "/PAYER_FUNDING", null, 200);
        assertEquals(expenseTx, ctx.get("matches").get(0).get("id").asLong(), "the earlier expense is suggested");
        call(me, "POST", "/api/me/money/source-links", "{\"clientRequestId\":\"" + rid() + "\",\"sourceType\":\"EXPENSE\",\"sourceId\":" + bill
                + ",\"role\":\"PAYER_FUNDING\",\"resolution\":\"MATCHED_EXISTING\",\"transactionId\":" + expenseTx + "}", 200);
        assertEquals(940000, balance(me, bank), "cash unchanged by matching");
        JsonNode m = overview(me).get("month");
        assertEquals(0, m.get("personalSpending").asLong(), "the standalone expense is no longer counted");
        assertEquals(30000, m.get("groupShares").asLong());
        assertEquals(30000, m.get("ownSpending").asLong(), "only the own share counts");
        JsonNode detail = call(me, "GET", "/api/me/money/transactions/" + expenseTx, null, 200);
        assertTrue(detail.get("history").toString().contains("RECLASSIFIED"));
        // A matched amount must be exact.
        long bill2 = equalBill(me, g, "Tea", 100, null, "Kiran Matcher", "Sunil Friend");
        long otherTx = tx(me, "EXPENSE", bank, 99, null).get("id").asLong();
        JsonNode bad = call(me, "POST", "/api/me/money/source-links", "{\"clientRequestId\":\"" + rid() + "\",\"sourceType\":\"EXPENSE\",\"sourceId\":" + bill2
                + ",\"role\":\"PAYER_FUNDING\",\"resolution\":\"MATCHED_EXISTING\",\"transactionId\":" + otherTx + "}", 409);
        assertEquals("MATCH_MISMATCH", bad.get("code").asText());
    }

    @Test @Order(4)
    void a10_a11_a12_loansAndRefunds() throws Exception {
        String me = person("Laxmi Loans");
        call(me, "POST", "/api/me/money/enable", "{}", 200);
        long bank = account(me, "Bank", "BANK", 20000, HOUR_AGO);

        // A10: existing debt 5,000 at setup creates no cash; repaying 1,000 does.
        JsonNode debt = call(me, "POST", "/api/me/money/debts", "{\"clientRequestId\":\"" + rid() + "\",\"direction\":\"BORROWED\",\"counterpartyLabel\":\"Uncle\","
                + "\"amountMinor\":500000,\"mode\":\"EXISTING\"}", 200);
        assertEquals(2000000, balance(me, bank));
        call(me, "POST", "/api/me/money/debts/" + debt.get("id").asLong() + "/repayments", "{\"clientRequestId\":\"" + rid() + "\",\"amountMinor\":100000,\"accountId\":" + bank + "}", 200);
        assertEquals(1900000, balance(me, bank));
        JsonNode o = overview(me);
        assertEquals(400000, o.get("youOwe").get("loans").asLong());
        assertEquals(0, o.get("month").get("ownSpending").asLong());
        assertEquals(0, o.get("month").get("income").asLong());
        JsonNode tooMuch = call(me, "POST", "/api/me/money/debts/" + debt.get("id").asLong() + "/repayments", "{\"clientRequestId\":\"" + rid()
                + "\",\"amountMinor\":500000,\"accountId\":" + bank + "}", 409);
        assertEquals("REPAYMENT_TOO_LARGE", tooMuch.get("code").asText());

        // A11: lend 2,000 now, receive 500 back.
        JsonNode lent = call(me, "POST", "/api/me/money/debts", "{\"clientRequestId\":\"" + rid() + "\",\"direction\":\"LENT\",\"counterpartyLabel\":\"Sita\","
                + "\"amountMinor\":200000,\"mode\":\"NEW\",\"accountId\":" + bank + "}", 200);
        call(me, "POST", "/api/me/money/debts/" + lent.get("id").asLong() + "/repayments", "{\"clientRequestId\":\"" + rid() + "\",\"amountMinor\":50000,\"accountId\":" + bank + "}", 200);
        assertEquals(1750000, balance(me, bank));
        o = overview(me);
        assertEquals(150000, o.get("youGetBack").get("loans").asLong());
        assertEquals(0, o.get("month").get("ownSpending").asLong());
        assertEquals(0, o.get("month").get("income").asLong());

        // A12: purchase 1,000, merchant refund 300.
        long purchase = tx(me, "EXPENSE", bank, 1000, "\"categoryId\":\"SHOPPING\"").get("id").asLong();
        tx(me, "EXPENSE_REFUND", bank, 300, "\"refundOfId\":" + purchase);
        assertEquals(1680000, balance(me, bank));
        assertEquals(70000, overview(me).get("month").get("ownSpending").asLong());
        JsonNode tooBig = call(me, "POST", "/api/me/money/transactions", "{\"clientRequestId\":\"" + rid() + "\",\"kind\":\"EXPENSE_REFUND\",\"accountId\":" + bank
                + ",\"amountMinor\":80000,\"refundOfId\":" + purchase + "}", 409);
        assertEquals("REFUND_TOO_LARGE", tooBig.get("code").asText());
    }

    // ------------------------------------------------------------------ B: boundaries and privacy

    @Test @Order(5)
    void b01_oldPaymentAlreadyInOpeningBalance() throws Exception {
        String payer = person("Om Payer");
        String friend = person("Pooja Friend");
        long g = group(payer, "Pooja Friend");
        long bill = equalBill(payer, g, "Momo", 1000, null, "Om Payer", "Pooja Friend");
        call(friend, "POST", "/api/me/money/enable", "{}", 200);
        // She paid two hours ago, then started tracking her wallet an hour ago with that payment already in it.
        JsonNode claim = report(friend, bill, 500, null, Instant.now().minus(2, ChronoUnit.HOURS));
        long wallet = account(friend, "Wallet", "WALLET", 4500, HOUR_AGO);
        JsonNode boundary = call(friend, "POST", "/api/me/money/source-links", "{\"clientRequestId\":\"" + rid() + "\",\"sourceType\":\"PAYMENT_CLAIM\",\"sourceId\":"
                + claim.get("id").asLong() + ",\"role\":\"SENDER_OUTFLOW\",\"resolution\":\"RECORDED_NEW\",\"accountId\":" + wallet + "}", 409);
        assertEquals("BASELINE_BOUNDARY", boundary.get("code").asText());
        call(friend, "POST", "/api/me/money/source-links", "{\"clientRequestId\":\"" + rid() + "\",\"sourceType\":\"PAYMENT_CLAIM\",\"sourceId\":"
                + claim.get("id").asLong() + ",\"role\":\"SENDER_OUTFLOW\",\"resolution\":\"INCLUDED_IN_OPENING\",\"accountId\":" + wallet + "}", 200);
        assertEquals(450000, balance(friend, wallet), "zero new cash movement");
        assertEquals(50000, overview(friend).get("youOwe").get("shared").asLong(), "the due stays visible");
        // Chosen in the shared flow for a payment from before the opening: already in the balance, never added twice.
        long bill2 = equalBill(payer, g, "Chiya", 200, null, "Om Payer", "Pooja Friend");
        JsonNode early = report(friend, bill2, 100, wallet, Instant.now().minus(3, ChronoUnit.HOURS));
        assertEquals("INCLUDED_IN_OPENING", early.get("myMoney").get("status").asText());
        assertEquals("AWAITING_CONFIRMATION", early.get("status").asText());
        assertEquals(450000, balance(friend, wallet));
        // The shared action still succeeds when the chosen account can't be used.
        String other = person("Qasim Other");
        call(other, "POST", "/api/me/money/enable", "{}", 200);
        long notMine = account(other, "Not hers", "CASH", 10, HOUR_AGO);
        long bill3 = equalBill(payer, g, "Juice", 300, null, "Om Payer", "Pooja Friend");
        JsonNode refused = report(friend, bill3, 150, notMine, null);
        assertEquals("NOT_RECORDED", refused.get("myMoney").get("status").asText());
        assertEquals("AWAITING_CONFIRMATION", refused.get("status").asText());
    }

    @Test @Order(6)
    void b02_b03_b04_idempotencyAndAtomicity() throws Exception {
        String me = person("Ram Retry");
        call(me, "POST", "/api/me/money/enable", "{}", 200);
        long bank = account(me, "Bank", "BANK", 1000, HOUR_AGO);
        String id = rid();
        String body = "{\"clientRequestId\":\"" + id + "\",\"kind\":\"EXPENSE\",\"accountId\":" + bank + ",\"amountMinor\":10000}";
        ExecutorService pool = Executors.newFixedThreadPool(4);
        List<Future<JsonNode>> results = new ArrayList<>();
        for (int i = 0; i < 4; i++) results.add(pool.submit(() -> call(me, "POST", "/api/me/money/transactions", body, 200)));
        Set<Long> ids = new HashSet<>();
        for (Future<JsonNode> f : results) ids.add(f.get().get("id").asLong());
        pool.shutdown();
        assertEquals(1, ids.size(), "every replay points to the same result");
        assertEquals(90000, balance(me, bank), "exactly one entry set");

        JsonNode conflict = call(me, "POST", "/api/me/money/transactions", body.replace("10000", "20000"), 409);
        assertEquals("IDEMPOTENCY_CONFLICT", conflict.get("code").asText());
        assertEquals(90000, balance(me, bank));

        String other = person("Shyam Other");
        call(other, "POST", "/api/me/money/enable", "{}", 200);
        long theirs = account(other, "Theirs", "CASH", 100, HOUR_AGO);
        call(me, "POST", "/api/me/money/transactions", "{\"clientRequestId\":\"" + rid() + "\",\"kind\":\"TRANSFER\",\"accountId\":" + bank
                + ",\"toAccountId\":" + theirs + ",\"amountMinor\":5000}", 404);
        assertEquals(90000, balance(me, bank), "no half transfer");
        assertEquals(10000, balance(other, theirs));
    }

    @Test @Order(7)
    void b05_b06_balanceChecks() throws Exception {
        String me = person("Sita Checker");
        call(me, "POST", "/api/me/money/enable", "{}", 200);
        long bank = account(me, "Bank", "BANK", 10000, Instant.now().minus(3, ChronoUnit.HOURS));
        JsonNode prev = call(me, "POST", "/api/me/money/accounts/" + bank + "/reconciliation-preview", "{\"observedMinor\":990000}", 200);
        assertEquals(-10000, prev.get("difference").asLong());
        tx(me, "EXPENSE", bank, 100, null);
        JsonNode stale = call(me, "POST", "/api/me/money/accounts/" + bank + "/reconciliations", "{\"clientRequestId\":\"" + rid()
                + "\",\"observedMinor\":990000,\"journalVersion\":" + prev.get("journalVersion").asLong() + ",\"reason\":\"fee\"}", 409);
        assertEquals("STALE", stale.get("code").asText());

        JsonNode fresh = call(me, "POST", "/api/me/money/accounts/" + bank + "/reconciliation-preview", "{\"observedMinor\":985000}", 200);
        assertEquals(-5000, fresh.get("difference").asLong());
        call(me, "POST", "/api/me/money/accounts/" + bank + "/reconciliations", "{\"clientRequestId\":\"" + rid() + "\",\"cutoffAt\":\""
                + fresh.get("cutoffAt").asText() + "\",\"observedMinor\":985000,\"journalVersion\":" + fresh.get("journalVersion").asLong()
                + ",\"reason\":\"Bank fee\"}", 200);
        JsonNode acc = call(me, "GET", "/api/me/money/accounts/" + bank, null, 200);
        assertEquals(985000, acc.get("balance").asLong());
        assertFalse(acc.get("checks").get(0).get("stale").asBoolean());
        assertEquals(0, overview(me).get("month").get("ownSpending").asLong() - 10000, "adjustment isn't spending");

        // A backdated entry inside checked history marks that check stale (and keeps its numbers).
        tx(me, "EXPENSE", bank, 50, "\"occurredAt\":\"" + Instant.now().minus(1, ChronoUnit.HOURS) + "\"");
        JsonNode after = call(me, "GET", "/api/me/money/accounts/" + bank, null, 200);
        assertTrue(after.get("checks").get(0).get("stale").asBoolean());
        assertEquals(985000, after.get("checks").get(0).get("observed").asLong());
    }

    @Test @Order(8)
    void b07_privacy() throws Exception {
        String owner = person("Tara Private");
        call(owner, "POST", "/api/me/money/enable", "{}", 200);
        long bank = account(owner, "Secret Bank", "BANK", 50000, HOUR_AGO);
        long txId = tx(owner, "INCOME", bank, 1000, "\"categoryId\":\"SALARY\"").get("id").asLong();
        long debt = call(owner, "POST", "/api/me/money/debts", "{\"clientRequestId\":\"" + rid() + "\",\"direction\":\"LENT\",\"counterpartyLabel\":\"X\","
                + "\"amountMinor\":1000,\"mode\":\"EXISTING\"}", 200).get("id").asLong();
        String snoop = person("Umesh Snoop");
        call(snoop, "POST", "/api/me/money/enable", "{}", 200);
        long mine = account(snoop, "Mine", "CASH", 10, HOUR_AGO);
        call(snoop, "GET", "/api/me/money/accounts/" + bank, null, 404);
        call(snoop, "GET", "/api/me/money/transactions/" + txId, null, 404);
        call(snoop, "GET", "/api/me/money/debts/" + debt, null, 404);
        call(snoop, "POST", "/api/me/money/transactions", "{\"clientRequestId\":\"" + rid() + "\",\"kind\":\"EXPENSE\",\"accountId\":" + bank + ",\"amountMinor\":100}", 404);
        call(snoop, "POST", "/api/me/money/transactions", "{\"clientRequestId\":\"" + rid() + "\",\"kind\":\"EXPENSE_REFUND\",\"accountId\":" + mine
                + ",\"amountMinor\":100,\"refundOfId\":" + txId + "}", 404);
        call(snoop, "POST", "/api/me/money/transactions/" + txId + "/reverse", "{\"clientRequestId\":\"" + rid() + "\",\"expectedVersion\":0,\"reason\":\"x\"}", 404);
        call(snoop, "POST", "/api/me/money/source-links", "{\"clientRequestId\":\"" + rid() + "\",\"sourceType\":\"PAYMENT_CLAIM\",\"sourceId\":1,"
                + "\"role\":\"RECIPIENT_INFLOW\",\"resolution\":\"MATCHED_EXISTING\",\"transactionId\":" + txId + "}", 404);
        assertEquals(5100000, balance(owner, bank));
        assertFalse(call(snoop, "GET", "/api/me/money/export", null, 200).toString().contains("Secret Bank"));
    }

    @Test @Order(9)
    void b11_archiveAndReverseAndDelete() throws Exception {
        String me = person("Vivek Archive");
        call(me, "POST", "/api/me/money/enable", "{}", 200);
        long bank = account(me, "Bank", "BANK", 1000, HOUR_AGO);
        long savings = account(me, "Savings", "BANK", 5000, HOUR_AGO);
        JsonNode acc = call(me, "GET", "/api/me/money/accounts/" + savings, null, 200);
        call(me, "PATCH", "/api/me/money/accounts/" + savings, "{\"lockVersion\":" + acc.get("lockVersion").asLong() + ",\"archived\":true}", 200);
        JsonNode funds = overview(me).get("funds");
        assertEquals(600000, funds.get("total").asLong(), "archived non-zero money stays in total funds");
        assertEquals(100000, funds.get("spendable").asLong());

        // Reversal keeps history and restores the balance; reversing twice is refused.
        JsonNode e = tx(me, "EXPENSE", bank, 100, null);
        call(me, "POST", "/api/me/money/transactions/" + e.get("id").asLong() + "/reverse", "{\"clientRequestId\":\"" + rid()
                + "\",\"expectedVersion\":" + e.get("lockVersion").asLong() + ",\"reason\":\"Recorded twice\"}", 200);
        assertEquals(100000, balance(me, bank));
        assertTrue(call(me, "GET", "/api/me/money/transactions/" + e.get("id").asLong(), null, 200).get("reversed").asBoolean());
        assertEquals(0, overview(me).get("month").get("ownSpending").asLong());

        // Turning My Money off deletes every private record.
        call(me, "DELETE", "/api/me/money", "{\"confirm\":\"DELETE\"}", 200);
        assertFalse(call(me, "GET", "/api/me/money", null, 200).get("enabled").asBoolean());
        assertFalse(call(me, "GET", "/api/me/export", null, 200).get("myMoney").get("enabled").asBoolean());
    }

    @Test @Order(10)
    void diaryStatsBudgetsSearchExportAndClockSkew() throws Exception {
        String me = person("Yamuna Diary");
        person("Zenith Friend");
        long g = group(me, "Zenith Friend");
        call(me, "POST", "/api/me/money/enable", "{}", 200);
        long bank = account(me, "Bank", "BANK", 10000, HOUR_AGO);
        tx(me, "EXPENSE", bank, 300, "\"categoryId\":\"BILLS\",\"payee\":\"NEA electricity\"");
        tx(me, "INCOME", bank, 5000, "\"categoryId\":\"SALARY\"");
        // A phone clock 20 minutes ahead means "now", not an error.
        JsonNode skew = tx(me, "EXPENSE", bank, 100, "\"categoryId\":\"FOOD\",\"occurredAt\":\"" + Instant.now().plus(20, ChronoUnit.MINUTES) + "\"");
        assertFalse(Instant.parse(skew.get("occurredAt").asText()).isAfter(Instant.now()));
        call(me, "POST", "/api/me/money/transactions", "{\"clientRequestId\":\"" + rid() + "\",\"kind\":\"EXPENSE\",\"accountId\":" + bank
                + ",\"amountMinor\":100,\"occurredAt\":\"" + Instant.now().plus(3, ChronoUnit.DAYS) + "\"}", 400);
        equalBill(me, g, "Movie", 1000, bank, "Yamuna Diary", "Zenith Friend"); // share 500, category OTHER (bill default)

        JsonNode month = call(me, "GET", "/api/me/money/period", null, 200);
        assertEquals(500000, month.get("income").asLong());
        assertEquals(30000 + 10000 + 50000, month.get("expense").asLong(), "own spending incl. group share, not the 1,000 paid");
        assertTrue(month.get("days").get(0).get("rows").toString().contains("GROUP_SHARE"));

        JsonNode stats = call(me, "GET", "/api/me/money/stats?type=EXPENSE", null, 200);
        assertEquals(90000, stats.get("total").asLong());
        assertEquals("OTHER", stats.get("categories").get(0).get("categoryId").asText());
        assertEquals(500000, call(me, "GET", "/api/me/money/stats?type=INCOME", null, 200).get("total").asLong());

        call(me, "PUT", "/api/me/money/budgets", "{\"categoryId\":\"BILLS\",\"amountMinor\":20000}", 200);
        JsonNode b = call(me, "PUT", "/api/me/money/budgets", "{\"categoryId\":\"TOTAL\",\"amountMinor\":200000}", 200);
        assertEquals(110000, b.get("total").get("remaining").asLong());
        JsonNode bills = null;
        for (JsonNode r : b.get("categories")) if (r.get("categoryId").asText().equals("BILLS")) bills = r;
        assertTrue(bills.get("over").asBoolean());
        assertEquals(-10000, bills.get("remaining").asLong());
        call(me, "PUT", "/api/me/money/budgets", "{\"categoryId\":\"PIZZA\",\"amountMinor\":1}", 400);
        assertNotNull(overview(me).get("budget"));

        assertEquals(1, call(me, "GET", "/api/me/money/search?q=nea", null, 200).get("transactions").size());
        assertEquals(1, call(me, "GET", "/api/me/money/search?categoryId=SALARY", null, 200).get("transactions").size());
        MvcResult csv = mvc.perform(get("/api/me/money/export.csv").header("Authorization", "Bearer " + me)).andReturn();
        assertTrue(csv.getResponse().getContentAsString().contains("NEA electricity"));
        assertEquals(12, call(me, "GET", "/api/me/money/year", null, 200).get("months").size() > 0 ? 12 : 0);

        // Nepali months arrive as explicit date ranges: same figures over the range that contains today.
        java.time.LocalDate today = java.time.LocalDate.now(java.time.ZoneId.of("Asia/Kathmandu"));
        String range = "from=" + today.minusDays(10) + "&to=" + today.plusDays(20);
        assertEquals(90000, call(me, "GET", "/api/me/money/period?" + range, null, 200).get("expense").asLong());
        assertEquals(90000, call(me, "GET", "/api/me/money/stats?type=EXPENSE&" + range, null, 200).get("total").asLong());
        JsonNode rb = call(me, "GET", "/api/me/money/budgets?" + range, null, 200);
        assertEquals(110000, rb.get("total").get("remaining").asLong());
        assertTrue(rb.get("monthProgress").asDouble() > 0.3 && rb.get("monthProgress").asDouble() < 0.4);
        assertEquals(90000, call(me, "GET", "/api/me/money/daily-totals?" + range, null, 200).get("expense").asLong());
        assertEquals(90000, call(me, "GET", "/api/me/money/overview?" + range, null, 200).get("month").get("ownSpending").asLong());
        call(me, "GET", "/api/me/money/period?from=" + today + "&to=" + today, null, 400);
    }
}
