package np.groupexpenses.premium;

import com.anthropic.client.AnthropicClient;
import com.anthropic.client.okhttp.AnthropicOkHttpClient;
import com.anthropic.models.messages.*;
import lombok.extern.slf4j.Slf4j;
import np.groupexpenses.chat.ChatController;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.common.Auth;
import np.groupexpenses.group.Membership;
import np.groupexpenses.group.MembershipRepository;
import np.groupexpenses.user.User;
import np.groupexpenses.user.UserRepository;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;

import java.net.URLEncoder;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.*;
import java.util.stream.Collectors;

/** Perks that were once Premium and are now free for everyone: status, the Jhamgat guide, avatar effects and nudges. */
@Slf4j
@RestController
@RequestMapping("/api/premium")
public class PremiumController {
    private final PremiumService premium;
    private final UserRepository users;
    private final MembershipRepository memberships;
    private final np.groupexpenses.group.GroupService groups;
    private final ChatController chat;
    private final np.groupexpenses.support.SupportEntities.BlockRepository blocks;
    private final AnthropicClient client;
    private final String model;

    public PremiumController(PremiumService premium, UserRepository users, MembershipRepository memberships,
                             np.groupexpenses.group.GroupService groups, ChatController chat,
                             np.groupexpenses.support.SupportEntities.BlockRepository blocks,
                             @Value("${app.explore.anthropic-key:}") String apiKey,
                             @Value("${app.explore.anthropic-url:}") String baseUrl,
                             @Value("${app.premium.model:claude-haiku-5-5}") String model) {
        this.premium = premium;
        this.users = users;
        this.memberships = memberships;
        this.groups = groups;
        this.chat = chat;
        this.blocks = blocks;
        this.model = model;
        AnthropicOkHttpClient.Builder b = AnthropicOkHttpClient.builder();
        this.client = apiKey == null || apiKey.isBlank() ? null
                : (baseUrl == null || baseUrl.isBlank() ? b : b.baseUrl(baseUrl.trim())).apiKey(apiKey.trim())
                .timeout(Duration.ofSeconds(40)).maxRetries(2).build();
    }

    private User me(Long userId) { return users.findById(userId).orElseThrow(); }

    @GetMapping
    public Map<String, Object> status(@Auth Long userId) { return premium.status(me(userId)); }

    // ------------------------------------------------------------------ the Premium guide

    public record Turn(String role, String text) {}
    public record GuideIn(List<Turn> messages) {}

    /**
     * One reply from the Jhamgat guide: a friendly helper that explains what the app can do and how to find it.
     * Stateless: the app sends the conversation so far (only the last few turns are used). A reply may end with
     * [[GO:key]] tokens; the app turns them into buttons that open that part of the app ("go" in the answer).
     */
    @PostMapping("/guide")
    public Map<String, Object> guide(@Auth Long userId, @RequestBody GuideIn in) {
        User u = me(userId);
        List<Turn> turns = in == null || in.messages() == null ? List.of() : in.messages();
        if (turns.isEmpty() || !"user".equals(turns.get(turns.size() - 1).role())) throw ApiException.bad("EMPTY", "Write a message first.");
        premium.useGuide(userId);
        String reply;
        List<String> go = new ArrayList<>();
        if (client == null) {
            reply = "Jhamgat is for you and your friends: chats, plans, splitting bills, games, places to go and your own money diary. "
                    + "Ask me how to do anything in the app.";
        } else {
            MessageCreateParams.Builder req = MessageCreateParams.builder()
                    .model(model)
                    .maxTokens(500L)
                    .system(system(u))
                    .outputConfig(OutputConfig.builder().effort(OutputConfig.Effort.LOW).build());
            // Alternate roles, starting with the person, the last 12 turns at most.
            List<Turn> recent = turns.subList(Math.max(0, turns.size() - 12), turns.size());
            String expect = "user";
            for (Turn t : recent) {
                String text = t.text() == null ? "" : t.text().trim();
                String role = "user".equals(t.role()) ? "user" : "assistant"; // "guide" or "assistant" from the app
                if (text.isEmpty() || !expect.equals(role)) continue;
                if (text.length() > 800) text = text.substring(0, 800);
                if ("user".equals(role)) req.addUserMessage(text);
                else req.addAssistantMessage(text);
                expect = "user".equals(expect) ? "assistant" : "user";
            }
            if ("user".equals(expect)) throw ApiException.bad("EMPTY", "Write a message first.");
            try {
                com.anthropic.models.messages.Message res = client.messages().create(req.build());
                reply = res.content().stream().flatMap(b -> b.text().stream()).map(TextBlock::text).collect(Collectors.joining()).trim();
            } catch (Exception e) {
                log.warn("Jhamgat guide: Claude failed: {}", e.toString());
                throw new ApiException(HttpStatus.BAD_GATEWAY, "GUIDE_UNAVAILABLE", "I can't answer right now. Try again in a moment.");
            }
            var m = java.util.regex.Pattern.compile("\\[\\[GO:([a-z]+)]]").matcher(reply);
            while (m.find()) if (GO.contains(m.group(1)) && !go.contains(m.group(1)) && go.size() < 2) go.add(m.group(1));
            reply = reply.replaceAll("\\[\\[[A-Z]+(:[a-z]*)?]]", "").replaceAll("\\*\\*|__", "").replaceAll("(?m)^#+\\s*", "").trim();
            if (reply.isEmpty()) reply = "Here you go.";
        }
        return Map.of("reply", reply, "go", go, "showPlans", false);
    }

    /** Places in the app the guide can send people to (the app knows the screen for each). */
    static final List<String> GO = List.of("avatar", "effects", "nudge", "theme", "buddy", "games", "explore", "assistant",
            "money", "newgroup", "newchat", "split", "patro", "archive");

    private String system(User u) {
        return """
                You are the Jhamgat guide inside the Jhamgat app (Nepal's app for friends). You talk to %s. Your job: help them \
                discover what Jhamgat can do and how to do it, warmly and honestly. Be friendly and short (2 to 4 sentences, no \
                Markdown, no lists longer than 4 lines), and answer in the language they use (English, Nepali or Romanised Nepali). \
                Sound like a helpful Nepali friend. Never invent features. Everything below is free for everyone; there is no paid plan.

                What Jhamgat has (and where):
                - Chats and groups with friends: photos, voice notes, polls, GIFs, stickers. Long-press a chat to archive it. 
                - Chat effects: bring thunder, rain, lava, fire, snow or fireworks to a chat, %d a day. In a chat, tap + then Effects. (effects)
                - Friend nudges: %d a day, ready-made cards like "Momo tonight?" or "Chiya break?". In a one-to-one chat, open the menu, then Send a nudge. (nudge)
                - Animated avatars everyone sees round your photo: fire, thunder, frost, stars, lava, aurora, smoke, cherry blossom and gold. Profile, then Look and feel. (avatar)
                - Light or dark mode for the whole app. Profile, then Look and feel. (theme)
                - Your Buddy: a 3D character with moods you can use as your picture and send as stickers. Profile, then Today's mood. (buddy)
                - Plans and outings with friends, splitting bills and settling up, scanning a bill. (split, newgroup)
                - Games: Chess, Ludo, Callbreak, Marriage with friends or the computer; Akshar word puzzle and Sudoku. Points and a leaderboard. (games)
                - Explore: ask for places to go, dates, trips and hangouts in Nepal, %d questions a day. (explore)
                - The Jhamgat assistant: reminders, notes, spending questions, %d messages a day. (assistant)
                - My money: personal accounts, spending diary, budgets. (money)
                - Today's Nepali date, festivals and ukhan, with an optional date block in the phone's notification bar. (patro)

                When it would help to open a part of the app, end your reply with up to two tokens like [[GO:effects]] using only \
                these keys: avatar, effects, nudge, theme, buddy, games, explore, assistant, money, newgroup, newchat, split, patro, archive. \
                Don't use a token in every reply.
                """.formatted(u.firstName(), premium.setting(PremiumService.EFFECTS_PER_DAY, 5), premium.setting(PremiumService.NUDGES_PER_DAY, 5),
                explore, assistant);
    }

    // ------------------------------------------------------------------ buying

    @Value("${app.explore.daily-questions:10}") int explore;
    @Value("${app.assistant.daily-messages:30}") int assistant;

    public record BuyIn(String plan) {}

    /** Premium is retired: nothing to buy. Kept so apps built while it existed get a clear answer. */
    @PostMapping("/request")
    public Map<String, Object> request(@Auth Long userId, @RequestBody BuyIn in) {
        User u = me(userId);
        if (!premium.visibleTo(u)) throw ApiException.forbidden("Everything in Jhamgat is free now. Enjoy!");
        if (premium.freeFor(userId)) {
            User g = premium.giftFree(u, in == null ? null : in.plan());
            Map<String, Object> m = new LinkedHashMap<>();
            m.put("free", true);
            m.put("until", g.getPremiumUntil());
            m.put("daysLeft", Math.max(1, (java.time.Duration.between(java.time.Instant.now(), g.getPremiumUntil()).toHours() + 23) / 24));
            m.put("name", u.getDisplayName());
            return m;
        }
        var r = premium.request(u, in == null ? null : in.plan());
        PremiumService.Plan p = premium.plan(r.getPlan());
        String wa = premium.whatsapp();
        String text = "Hi Jhamgat! I'd like Jhamgat Premium: " + p.label() + " (NPR " + r.getPrice() + ").\n"
                + "My Jhamgat name: " + u.getDisplayName() + "\nMy number: " + u.getPhone() + "\nRequest #" + r.getId();
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("id", r.getId());
        m.put("plan", p.code());
        m.put("price", r.getPrice());
        m.put("whatsappUrl", wa == null || wa.isBlank() ? null : "https://wa.me/" + wa + "?text=" + URLEncoder.encode(text, StandardCharsets.UTF_8).replace("+", "%20"));
        return m;
    }

    // ------------------------------------------------------------------ Premium perks

    public record AuraIn(String aura) {}

    @PutMapping("/aura")
    @Transactional
    public Map<String, Object> aura(@Auth Long userId, @RequestBody AuraIn in) {
        User u = me(userId);
        String a = in == null || in.aura() == null || in.aura().isBlank() ? null : in.aura().trim().toLowerCase();
        if (a != null && !PremiumService.AURAS.contains(a)) throw ApiException.bad("AURA", "That effect isn't available.");
        u.setAvatarAura(a);
        users.save(u);
        return premium.status(u);
    }

    public record NudgeIn(Long userId, String template) {}

    /** Sends a friend a styled nudge in your one-to-one chat (with a notification), a few a day. */
    @PostMapping("/nudge")
    @Transactional
    public Map<String, Object> nudge(@Auth Long userId, @RequestBody NudgeIn in) {
        if (in == null || in.userId() == null || in.userId().equals(userId)) throw ApiException.bad("PERSON", "Pick a friend to nudge.");
        String text = PremiumService.NUDGES.get(in.template() == null ? "" : in.template());
        if (text == null) throw ApiException.bad("TEMPLATE", "Pick a nudge.");
        if (!sharesGroup(userId, in.userId())) throw ApiException.forbidden("You can nudge friends you share a chat or group with.");
        if (blocks.findByBlockerIdAndBlockedId(in.userId(), userId).isPresent() || blocks.findByBlockerIdAndBlockedId(userId, in.userId()).isPresent()) {
            throw ApiException.forbidden("You can't nudge this person.");
        }
        premium.useNudge(userId);
        Map<String, Object> direct = groups.direct(userId, in.userId());
        Long gid = ((Number) direct.get("id")).longValue();
        chat.sendNudge(userId, gid, in.template(), text);
        return Map.of("groupId", gid, "nudgesLeft", premium.nudgesLeft(userId));
    }

    private boolean sharesGroup(Long a, Long b) {
        Set<Long> ga = memberships.findByUserId(a).stream().filter(Membership::isActive).map(Membership::getGroupId).collect(Collectors.toSet());
        return memberships.findByUserId(b).stream().filter(Membership::isActive).anyMatch(m -> ga.contains(m.getGroupId()));
    }
}
