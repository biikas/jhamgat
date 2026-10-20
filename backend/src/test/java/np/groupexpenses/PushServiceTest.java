package np.groupexpenses;

import np.groupexpenses.activity.ActivityItem;
import np.groupexpenses.activity.ActivityService;
import np.groupexpenses.push.FcmSender;
import np.groupexpenses.push.PushToken;
import np.groupexpenses.push.PushTokenRepository;
import np.groupexpenses.user.User;
import np.groupexpenses.user.UserRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Primary;
import org.springframework.test.context.ActiveProfiles;

import java.util.List;
import java.util.Map;
import java.util.concurrent.CopyOnWriteArrayList;

import static org.assertj.core.api.Assertions.assertThat;
import static org.awaitility.Awaitility.await;

/** Push notifications: what reaches a phone, with which sound/channel, and token clean-up. FCM itself is faked. */
@SpringBootTest
@ActiveProfiles({"dev", "test"})
class PushServiceTest {
    record Sent(String token, Map<String, Object> message) {}

    static final List<Sent> SENT = new CopyOnWriteArrayList<>();

    @TestConfiguration
    static class FakeFcm {
        @Bean
        @Primary
        FcmSender fakeFcmSender() {
            return new FcmSender("") {
                @Override public boolean isEnabled() { return true; }
                @Override public Result send(String token, Map<String, Object> message) {
                    SENT.add(new Sent(token, message));
                    return token.startsWith("dead") ? Result.UNREGISTERED : Result.SENT;
                }
            };
        }
    }

    @Autowired ActivityService activity;
    @Autowired PushTokenRepository tokens;
    @Autowired UserRepository users;
    User u;

    @BeforeEach
    void setUp() {
        SENT.clear();
        u = new User();
        u.setPhone("+97798" + System.nanoTime() % 100000000);
        u.setDisplayName("Push Test");
        u.setQuietStartHour(0);
        u.setQuietEndHour(0); // no quiet hours, so the sound is always on in these tests
        u = users.save(u);
        PushToken t = new PushToken();
        t.setUserId(u.getId());
        t.setToken("tok-" + u.getId());
        t.setPlatform("ANDROID");
        tokens.save(t);
    }

    @SuppressWarnings("unchecked")
    static Map<String, Object> androidNotification(Sent s) {
        return (Map<String, Object>) ((Map<String, Object>) s.message().get("android")).get("notification");
    }

    @Test
    void paymentActivityIsPushedWithSoundOnTheMoneyChannel() {
        activity.notify(u.getId(), "PAYMENTS", "CONFIRM_CLAIM", "Riya says she paid you NPR 600", "For Dinner", 1L, 999L, "CLAIM", 5L, true);
        await().until(() -> !SENT.isEmpty());
        Sent s = SENT.get(0);
        assertThat(s.token()).isEqualTo("tok-" + u.getId());
        assertThat(((Map<?, ?>) s.message().get("notification")).get("title")).isEqualTo("Riya says she paid you NPR 600");
        assertThat(androidNotification(s)).containsEntry("channel_id", "money2").containsEntry("sound", "jhamgat_soft")
                .containsEntry("visibility", "PRIVATE");
        assertThat((Map<String, Object>) s.message().get("data")).containsEntry("refType", "CLAIM").containsEntry("refId", "5");
    }

    @Test
    void ownActionsAndSwitchedOffCategoriesAreNotPushed() throws Exception {
        u.setNotifyPlans(false);
        users.save(u);
        activity.notify(u.getId(), "PAYMENTS", "CLAIM_CONFIRMED", "You", null, 1L, u.getId(), "CLAIM", 1L, false); // own action
        activity.notify(u.getId(), "PLANS", "RSVP", "Are you going?", null, 1L, 999L, "OUTING", 1L, true);       // plans off
        Thread.sleep(500);
        assertThat(SENT).isEmpty();
    }

    @Test
    void quietHoursMeanSilentChannel() {
        u.setQuietStartHour(0);
        u.setQuietEndHour(23); // quiet 00:00–23:00, i.e. almost all day
        users.save(u);
        int hour = java.time.ZonedDateTime.now(java.time.ZoneId.of("Asia/Kathmandu")).getHour();
        activity.notify(u.getId(), "EXPENSES", "SHARE_DUE", "Your share: NPR 800", null, 1L, 999L, "EXPENSE", 1L, true);
        activity.notify(u.getId(), "PAYMENTS", "REMINDER", "A friendly nudge from Asha", null, 1L, 999L, "EXPENSE", 1L, true);
        await().until(() -> SENT.size() >= 2);
        // Bills still ring during quiet hours; only friendly reminders go silent.
        Sent bill = SENT.stream().filter(x -> "SHARE_DUE".equals(((Map<?, ?>) x.message().get("data")).get("type"))).findFirst().orElseThrow();
        Sent nudge = SENT.stream().filter(x -> "REMINDER".equals(((Map<?, ?>) x.message().get("data")).get("type"))).findFirst().orElseThrow();
        assertThat(androidNotification(bill)).containsEntry("channel_id", "money2").containsEntry("sound", "jhamgat_soft");
        if (hour < 23) {
            assertThat(androidNotification(nudge)).containsEntry("channel_id", "quiet").doesNotContainKey("sound");
        }
    }

    @Autowired np.groupexpenses.push.PushService push;

    @Test
    @SuppressWarnings("unchecked")
    void chatMessagesAreSentAsConversationData() {
        push.onChatMessage(u.getId(), 7L, "Friday Friends", 999L, "Asha", 42L, "Momo at 7?");
        await().until(() -> !SENT.isEmpty());
        Map<String, Object> m = SENT.get(0).message();
        assertThat(m).doesNotContainKey("notification"); // the app builds the notification itself
        assertThat((Map<String, Object>) m.get("data")).containsEntry("kind", "chat").containsEntry("groupName", "Friday Friends")
                .containsEntry("senderName", "Asha").containsEntry("text", "Momo at 7?").containsEntry("messageId", "42");
    }

    @Test
    void chatActivityItemsDontSendASecondPush() throws Exception {
        activity.notify(u.getId(), "MESSAGES", "MESSAGE", "Asha messaged you", "Friday Friends", 1L, 999L, "GROUP", 1L, false);
        Thread.sleep(500);
        assertThat(SENT).isEmpty();
    }

    @Test
    void deadTokensAreRemoved() {
        PushToken dead = new PushToken();
        dead.setUserId(u.getId());
        dead.setToken("dead-" + u.getId());
        tokens.save(dead);
        activity.notify(u.getId(), "GROUP", "MEMBER_JOINED", "Asha joined Friday Friends", null, 1L, 999L, "GROUP", 1L, false);
        await().until(() -> SENT.size() >= 2 && tokens.findByToken("dead-" + u.getId()).isEmpty());
        assertThat(tokens.findByToken("tok-" + u.getId())).isPresent();
    }
}
