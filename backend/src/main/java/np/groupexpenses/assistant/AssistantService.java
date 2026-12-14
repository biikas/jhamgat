package np.groupexpenses.assistant;

import com.anthropic.client.AnthropicClient;
import com.anthropic.client.okhttp.AnthropicOkHttpClient;
import com.anthropic.core.JsonValue;
import com.anthropic.errors.AnthropicIoException;
import com.anthropic.errors.AnthropicServiceException;
import com.anthropic.errors.RateLimitException;
import com.anthropic.models.messages.*;
import com.fasterxml.jackson.databind.ObjectMapper;
import lombok.extern.slf4j.Slf4j;
import np.groupexpenses.assistant.AssistantEntities.*;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.user.UserLookup;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;

import java.time.*;
import java.time.format.DateTimeFormatter;
import java.util.*;

/**
 * The Jhamgat assistant: a private chat that sets reminders (delivered into the person's Jhamgat chat with a
 * notification) and remembers things they ask it to. Free, with per-person limits set in the server's settings
 * (app.assistant.* / ASSISTANT_* environment variables).
 */
@Slf4j
@Service
public class AssistantService {
    public static final ZoneId NEPAL = ZoneId.of("Asia/Kathmandu");
    private static final int MAX_STEPS = 6;
    private static final DateTimeFormatter SHOW = DateTimeFormatter.ofPattern("EEE d MMM yyyy, h:mm a", Locale.ENGLISH);

    private final TurnRepository turns;
    private final MemoryRepository memories;
    private final ReminderRepository reminders;
    private final UserLookup users;
    private final ObjectMapper json;
    private final AnthropicClient client;
    private final String model;

    /** Limits per person. */
    final int dailyMessages;
    final int maxReminders;
    final int maxMemories;
    private final int historyTurns;

    public AssistantService(TurnRepository turns, MemoryRepository memories, ReminderRepository reminders, UserLookup users,
                            ObjectMapper json,
                            @Value("${app.explore.anthropic-key:}") String apiKey,
                            @Value("${app.explore.anthropic-url:}") String baseUrl,
                            @Value("${app.assistant.enabled:true}") boolean enabled,
                            @Value("${app.assistant.model:claude-haiku-5-5}") String model,
                            @Value("${app.assistant.daily-messages:20}") int dailyMessages,
                            @Value("${app.assistant.max-reminders:10}") int maxReminders,
                            @Value("${app.assistant.max-memories:30}") int maxMemories,
                            @Value("${app.assistant.history-turns:12}") int historyTurns) {
        this.turns = turns;
        this.memories = memories;
        this.reminders = reminders;
        this.users = users;
        this.json = json;
        this.model = model;
        this.dailyMessages = dailyMessages;
        this.maxReminders = maxReminders;
        this.maxMemories = maxMemories;
        this.historyTurns = historyTurns;
        AnthropicOkHttpClient.Builder b = AnthropicOkHttpClient.builder();
        this.client = !enabled || apiKey == null || apiKey.isBlank() ? null
                : (baseUrl == null || baseUrl.isBlank() ? b : b.baseUrl(baseUrl.trim()))
                .apiKey(apiKey.trim()).timeout(Duration.ofSeconds(45)).maxRetries(2).build();
    }

    public boolean enabled() { return client != null; }

    static Instant startOfToday() {
        return LocalDate.now(NEPAL).atStartOfDay(NEPAL).toInstant();
    }

    public int messagesLeftToday(Long userId) {
        long used = turns.countByUserIdAndRoleAndCreatedAtAfter(userId, "user", startOfToday());
        return (int) Math.max(0, dailyMessages - used);
    }

    // ------------------------------------------------------------------ what the app shows

    public Map<String, Object> state(Long userId) {
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("enabled", enabled());
        List<Turn> recent = new ArrayList<>(turns.findTop40ByUserIdOrderByIdDesc(userId));
        Collections.reverse(recent);
        m.put("messages", recent.stream().map(t -> Map.of("id", t.getId(), "role", t.getRole(), "text", t.getBody(), "at", t.getCreatedAt())).toList());
        m.put("reminders", reminders.findByUserIdAndStatusOrderByDueAtAsc(userId, Reminder.Status.PENDING).stream().map(AssistantService::view).toList());
        m.put("memories", memories.findByUserIdOrderByIdAsc(userId).stream().map(x -> Map.of("id", x.getId(), "fact", x.getFact())).toList());
        m.put("limits", Map.of("dailyMessages", dailyMessages, "messagesLeft", messagesLeftToday(userId),
                "maxReminders", maxReminders, "maxMemories", maxMemories));
        return m;
    }

    static Map<String, Object> view(Reminder r) {
        return Map.of("id", r.getId(), "text", r.getText(), "dueAt", r.getDueAt());
    }

    // ------------------------------------------------------------------ talking

    public record Reply(String text, int messagesLeft) {}

    public Reply ask(Long userId, String text) {
        if (!enabled()) throw new ApiException(HttpStatus.SERVICE_UNAVAILABLE, "ASSISTANT_OFF", "The assistant isn't switched on yet.");
        String q = text == null ? "" : text.trim();
        if (q.isEmpty()) throw ApiException.bad("EMPTY", "Write a message first.");
        if (q.length() > 1000) q = q.substring(0, 1000);
        int left = messagesLeftToday(userId);
        if (left <= 0) {
            throw new ApiException(HttpStatus.TOO_MANY_REQUESTS, "ASSISTANT_LIMIT",
                    "You've used today's " + dailyMessages + " free messages. Your reminders still work; chat again tomorrow.");
        }

        List<Turn> recent = new ArrayList<>(turns.findTop40ByUserIdOrderByIdDesc(userId).stream().limit(historyTurns).toList());
        Collections.reverse(recent);

        MessageCreateParams.Builder req = MessageCreateParams.builder()
                .model(model)
                .maxTokens(1200L)
                .system(system(userId))
                .outputConfig(OutputConfig.builder().effort(OutputConfig.Effort.LOW).build())
                .addTool(tool("set_reminder", "Create a reminder. At the time, the person gets a notification and a message in their Jhamgat chat.",
                        Map.of("text", Map.of("type", "string", "description", "What to remind them about, short, in their words (e.g. \"Call mum\")."),
                                "when", Map.of("type", "string", "description", "Local Nepal date and time, ISO format without zone, e.g. 2026-12-11T09:00.")),
                        List.of("text", "when")))
                .addTool(tool("list_reminders", "List the person's upcoming reminders with their ids.", Map.of(), List.of()))
                .addTool(tool("cancel_reminder", "Cancel one upcoming reminder.",
                        Map.of("id", Map.of("type", "integer", "description", "The reminder id.")), List.of("id")))
                .addTool(tool("remember", "Save a fact the person wants you to remember (e.g. a birthday, a preference, a plate number).",
                        Map.of("fact", Map.of("type", "string", "description", "The fact, in one short sentence.")), List.of("fact")))
                .addTool(tool("forget", "Delete one saved fact.",
                        Map.of("id", Map.of("type", "integer", "description", "The fact id.")), List.of("id")));

        String expect = "user";
        for (Turn t : recent) {
            if (!expect.equals(t.getRole())) continue;
            if ("user".equals(t.getRole())) req.addUserMessage(t.getBody());
            else req.addAssistantMessage(t.getBody());
            expect = "user".equals(expect) ? "assistant" : "user";
        }
        if ("assistant".equals(expect)) req.addAssistantMessage("(answered)");
        req.addUserMessage(q);

        StringBuilder reply = new StringBuilder();
        for (int step = 0; step < MAX_STEPS; step++) {
            com.anthropic.models.messages.Message res = call(req.build());
            StopReason stop = res.stopReason().orElse(null);
            if (StopReason.REFUSAL.equals(stop)) {
                reply.setLength(0);
                reply.append("I can't help with that. I can set reminders and remember things for you.");
                break;
            }
            reply.setLength(0);
            List<ContentBlockParam> results = new ArrayList<>();
            for (ContentBlock block : res.content()) {
                block.text().ifPresent(t -> reply.append(t.text()));
                Optional<ToolUseBlock> tu = block.toolUse();
                if (tu.isEmpty()) continue;
                ToolUseBlock use = tu.get();
                String result;
                boolean error = false;
                try {
                    @SuppressWarnings("unchecked")
                    Map<String, Object> in = json.convertValue(use._input().convert(Object.class), Map.class);
                    result = runTool(userId, use.name(), in == null ? Map.of() : in);
                } catch (ApiException e) {
                    result = e.getMessage();
                    error = true;
                } catch (Exception e) {
                    log.warn("Assistant tool {} failed: {}", use.name(), e.toString());
                    result = "That didn't work.";
                    error = true;
                }
                results.add(ContentBlockParam.ofToolResult(ToolResultBlockParam.builder().toolUseId(use.id()).content(result).isError(error).build()));
            }
            if (!StopReason.TOOL_USE.equals(stop) || results.isEmpty()) break;
            req.addMessage(res);
            req.addUserMessageOfContentBlockParams(results);
        }
        String answer = reply.toString().replaceAll("\\*\\*|__", "").replaceAll("(?m)^#+\\s*", "").trim();
        if (answer.isEmpty()) answer = "Done.";
        if (answer.length() > 3900) answer = answer.substring(0, 3900);
        save(userId, "user", q);
        save(userId, "assistant", answer);
        return new Reply(answer, Math.max(0, left - 1));
    }

    private void save(Long userId, String role, String body) {
        Turn t = new Turn();
        t.setUserId(userId);
        t.setRole(role);
        t.setBody(body);
        turns.save(t);
    }

    private String system(Long userId) {
        ZonedDateTime now = ZonedDateTime.now(NEPAL);
        String name = users.get(userId).firstName();
        StringBuilder s = new StringBuilder();
        s.append("""
                You are the Jhamgat assistant inside the Jhamgat app (Nepal). You help one person with reminders and with \
                remembering things for them. Be warm, brief and practical: one to three short sentences, plain text, no Markdown.
                Reply in the language the person writes in (English, Nepali, or Nepali in Roman letters).

                What you can do, only through your tools: set, list and cancel reminders; remember and forget facts.
                Reminders arrive as a notification and a message in their Jhamgat chat at the chosen time.
                When a time is vague, pick a sensible one and say which (morning 8:00 AM, afternoon 2:00 PM, evening 6:00 PM, \
                tonight 8:00 PM). Times are Nepal time. Never set a reminder in the past. After setting one, confirm the \
                day and time in words.
                Use saved facts when they help (for example "remind me on Sita's birthday" when her birthday is saved). Save a \
                fact only when the person asks you to remember something, or clearly tells you something to keep.
                You cannot send messages to other people, see their chats, bills or money, book anything, or make payments. \
                Say so kindly if asked, and suggest what they can do in the app instead.
                You can also answer short everyday questions, but keep it short. Never give medical, legal or investment advice \
                beyond general information.
                """);
        s.append("\nNow: ").append(now.format(SHOW)).append(" (Nepal time). Today is ").append(now.getDayOfWeek().getDisplayName(java.time.format.TextStyle.FULL, Locale.ENGLISH)).append(".\n");
        s.append("The person's first name: ").append(name).append(".\n");
        List<Memory> mem = memories.findByUserIdOrderByIdAsc(userId);
        s.append("\nSaved facts (").append(mem.size()).append(" of ").append(maxMemories).append("):\n");
        if (mem.isEmpty()) s.append("(none)\n");
        mem.forEach(x -> s.append("- [").append(x.getId()).append("] ").append(x.getFact()).append('\n'));
        List<Reminder> rs = reminders.findByUserIdAndStatusOrderByDueAtAsc(userId, Reminder.Status.PENDING);
        s.append("\nUpcoming reminders (").append(rs.size()).append(" of ").append(maxReminders).append("):\n");
        if (rs.isEmpty()) s.append("(none)\n");
        rs.forEach(r -> s.append("- [").append(r.getId()).append("] ").append(r.getDueAt().atZone(NEPAL).format(SHOW)).append(": ").append(r.getText()).append('\n'));
        return s.toString();
    }

    public String runTool(Long userId, String name, Map<String, Object> in) throws Exception {
        switch (name) {
            case "set_reminder" -> {
                String text = str(in.get("text"));
                if (text.isEmpty()) throw ApiException.bad("EMPTY", "Say what the reminder is about.");
                if (text.length() > 300) text = text.substring(0, 300);
                LocalDateTime when;
                try {
                    String w = str(in.get("when"));
                    when = w.length() > 19 ? OffsetDateTime.parse(w).atZoneSameInstant(NEPAL).toLocalDateTime() : LocalDateTime.parse(w);
                } catch (Exception e) {
                    throw ApiException.bad("WHEN", "The time wasn't understood. Use the form 2026-12-11T09:00.");
                }
                Instant due = when.atZone(NEPAL).toInstant();
                if (due.isBefore(Instant.now().plusSeconds(30))) throw ApiException.bad("PAST", "That time has already passed. Ask for a time in the future.");
                if (due.isAfter(Instant.now().plus(Duration.ofDays(366)))) throw ApiException.bad("FAR", "Reminders can be set up to one year ahead.");
                if (reminders.countByUserIdAndStatus(userId, Reminder.Status.PENDING) >= maxReminders) {
                    throw ApiException.bad("LIMIT", "They already have " + maxReminders + " upcoming reminders, the most allowed. One must be cancelled or pass first.");
                }
                Reminder r = new Reminder();
                r.setUserId(userId);
                r.setText(text);
                r.setDueAt(due);
                r = reminders.save(r);
                return "Reminder " + r.getId() + " set for " + when.atZone(NEPAL).format(SHOW) + ".";
            }
            case "list_reminders" -> {
                List<Reminder> rs = reminders.findByUserIdAndStatusOrderByDueAtAsc(userId, Reminder.Status.PENDING);
                if (rs.isEmpty()) return "No upcoming reminders.";
                StringBuilder b = new StringBuilder();
                rs.forEach(r -> b.append('[').append(r.getId()).append("] ").append(r.getDueAt().atZone(NEPAL).format(SHOW)).append(": ").append(r.getText()).append('\n'));
                return b.toString();
            }
            case "cancel_reminder" -> {
                Reminder r = reminders.findByIdAndUserId(num(in.get("id")), userId)
                        .filter(x -> x.getStatus() == Reminder.Status.PENDING)
                        .orElseThrow(() -> ApiException.bad("NOT_FOUND", "No upcoming reminder with that id."));
                r.setStatus(Reminder.Status.CANCELLED);
                reminders.save(r);
                return "Cancelled reminder " + r.getId() + ".";
            }
            case "remember" -> {
                String fact = str(in.get("fact"));
                if (fact.isEmpty()) throw ApiException.bad("EMPTY", "Nothing to remember.");
                if (fact.length() > 300) fact = fact.substring(0, 300);
                if (memories.countByUserId(userId) >= maxMemories) {
                    throw ApiException.bad("LIMIT", "Already " + maxMemories + " saved facts, the most allowed. One must be forgotten first.");
                }
                Memory m = new Memory();
                m.setUserId(userId);
                m.setFact(fact);
                m = memories.save(m);
                return "Saved as fact " + m.getId() + ".";
            }
            case "forget" -> {
                Memory m = memories.findByIdAndUserId(num(in.get("id")), userId)
                        .orElseThrow(() -> ApiException.bad("NOT_FOUND", "No saved fact with that id."));
                memories.delete(m);
                return "Forgotten.";
            }
            default -> throw ApiException.bad("TOOL", "Unknown tool.");
        }
    }

    // ------------------------------------------------------------------ managing from the app

    public void cancelReminder(Long userId, Long id) {
        Reminder r = reminders.findByIdAndUserId(id, userId).orElseThrow(() -> ApiException.notFound("Reminder"));
        if (r.getStatus() == Reminder.Status.PENDING) {
            r.setStatus(Reminder.Status.CANCELLED);
            reminders.save(r);
        }
    }

    public void forget(Long userId, Long id) {
        memories.delete(memories.findByIdAndUserId(id, userId).orElseThrow(() -> ApiException.notFound("Saved fact")));
    }

    @org.springframework.transaction.annotation.Transactional
    public void clearHistory(Long userId) {
        turns.deleteByUserId(userId);
    }

    // ------------------------------------------------------------------ helpers

    private com.anthropic.models.messages.Message call(MessageCreateParams p) {
        try {
            return client.messages().create(p);
        } catch (RateLimitException e) {
            throw new ApiException(HttpStatus.TOO_MANY_REQUESTS, "ASSISTANT_BUSY", "The assistant is busy right now. Try again in a minute.");
        } catch (AnthropicServiceException e) {
            log.warn("Assistant: Claude API error {}: {}", e.statusCode(), e.getMessage());
            throw new ApiException(HttpStatus.BAD_GATEWAY, "ASSISTANT_UNAVAILABLE", "The assistant can't answer right now. Try again in a moment.");
        } catch (AnthropicIoException e) {
            log.warn("Assistant: Claude API unreachable: {}", e.toString());
            throw new ApiException(HttpStatus.BAD_GATEWAY, "ASSISTANT_UNAVAILABLE", "The assistant can't answer right now. Try again in a moment.");
        }
    }

    private static Tool tool(String name, String description, Map<String, Object> props, List<String> required) {
        Tool.InputSchema.Properties.Builder pb = Tool.InputSchema.Properties.builder();
        props.forEach((k, v) -> pb.putAdditionalProperty(k, JsonValue.from(v)));
        return Tool.builder().name(name).description(description)
                .inputSchema(Tool.InputSchema.builder().properties(pb.build()).required(required).build()).build();
    }

    private static String str(Object o) { return o == null ? "" : String.valueOf(o).trim(); }

    private static Long num(Object o) {
        if (o instanceof Number n) return n.longValue();
        try {
            return Long.parseLong(str(o));
        } catch (NumberFormatException e) {
            throw ApiException.bad("ID", "That id isn't a number.");
        }
    }
}
