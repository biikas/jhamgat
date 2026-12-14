package np.groupexpenses.push;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertSame;

import java.util.LinkedHashMap;
import java.util.Map;
import org.junit.jupiter.api.Test;

class PushToneTest {
    private static Map<String, Object> msg(String channel) {
        Map<String, Object> n = new LinkedHashMap<>(Map.of("channel_id", channel, "sound", PushService.SOUND));
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("android", new LinkedHashMap<>(Map.of("priority", "high", "notification", n)));
        m.put("data", new LinkedHashMap<>(Map.of("channel", channel)));
        return m;
    }

    @SuppressWarnings("unchecked")
    private static Map<String, Object> note(Map<String, Object> m) {
        return (Map<String, Object>) ((Map<String, Object>) m.get("android")).get("notification");
    }

    @Test
    void devicesWithoutAChoiceGetTheMessageUnchanged() {
        Map<String, Object> m = msg("money2");
        assertSame(m, PushService.forDevice(m, null));
        assertSame(m, PushService.forDevice(m, "unknown"));
    }

    @Test
    void aChosenToneUsesItsOwnChannelAndSound() {
        Map<String, Object> m = msg("money2");
        Map<String, Object> out = PushService.forDevice(m, "bowl");
        assertEquals("money2_bowl", note(out).get("channel_id"));
        assertEquals("jhamgat_bowl", note(out).get("sound"));
        assertEquals("money2_bowl", ((Map<?, ?>) out.get("data")).get("channel"));
        assertEquals("money2", note(m).get("channel_id"), "the shared message is not changed");
        assertEquals("default", note(PushService.forDevice(msg("plans2"), "system")).get("sound"));
    }

    @Test
    void quietHoursStaySilent() {
        assertEquals("quiet", note(PushService.forDevice(msg("quiet"), "bowl")).get("channel_id"));
    }
}
