package np.groupexpenses.assistant;

import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import np.groupexpenses.assistant.AssistantEntities.Reminder;
import np.groupexpenses.assistant.AssistantEntities.ReminderRepository;
import np.groupexpenses.common.Auth;
import np.groupexpenses.official.OfficialThreads;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.web.bind.annotation.*;

import java.time.Instant;
import java.util.Map;

/** The assistant screen's API, and the job that delivers reminders when they're due. */
@Slf4j
@RestController
@RequestMapping("/api/assistant")
@RequiredArgsConstructor
public class AssistantController {
    private final AssistantService assistant;
    private final ReminderRepository reminders;
    private final OfficialThreads official;

    record Ask(String text) {}

    @GetMapping
    public Map<String, Object> state(@Auth Long userId) {
        return assistant.state(userId);
    }

    @PostMapping("/ask")
    public Map<String, Object> ask(@Auth Long userId, @RequestBody Ask in) {
        AssistantService.Reply r = assistant.ask(userId, in.text());
        Map<String, Object> s = assistant.state(userId);
        s.put("reply", r.text());
        return s;
    }

    @DeleteMapping("/reminders/{id}")
    public Map<String, Object> cancel(@Auth Long userId, @PathVariable Long id) {
        assistant.cancelReminder(userId, id);
        return assistant.state(userId);
    }

    @DeleteMapping("/memories/{id}")
    public Map<String, Object> forget(@Auth Long userId, @PathVariable Long id) {
        assistant.forget(userId, id);
        return assistant.state(userId);
    }

    @DeleteMapping("/history")
    public Map<String, Object> clear(@Auth Long userId) {
        assistant.clearHistory(userId);
        return assistant.state(userId);
    }

    /**
     * Every 30 s: due reminders go out as a message from Jhamgat in the person's Jhamgat chat, which also sends the
     * push notification. Each is marked sent first, so a crash can't send it twice.
     */
    @Scheduled(fixedDelay = 30_000, initialDelay = 20_000)
    public void deliver() {
        for (Reminder r : reminders.findTop100ByStatusAndDueAtLessThanEqualOrderByDueAtAsc(Reminder.Status.PENDING, Instant.now())) {
            try {
                r.setStatus(Reminder.Status.SENT);
                r.setSentAt(Instant.now());
                reminders.save(r);
                var thread = official.ensure(r.getUserId());
                official.post(thread.getId(), "⏰ Reminder: " + r.getText(), null, null, true);
            } catch (RuntimeException e) {
                log.warn("Reminder {} could not be delivered: {}", r.getId(), e.toString());
            }
        }
    }
}
