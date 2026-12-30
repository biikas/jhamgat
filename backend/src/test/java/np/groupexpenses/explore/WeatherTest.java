package np.groupexpenses.explore;

import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Test;

import java.time.Instant;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.*;

class WeatherTest {
    final ObjectMapper json = new ObjectMapper();

    Map<String, Object> parse(String symbol, String time, String now) throws Exception {
        String body = "{\"properties\":{\"timeseries\":[{\"time\":\"" + time + "\",\"data\":{\"instant\":{\"details\":{\"air_temperature\":11.6}},"
                + "\"next_1_hours\":{\"summary\":{\"symbol_code\":\"" + symbol + "\"}}}}]}}";
        return Weather.parse(json.readTree(body), 85.32, Instant.parse(now));
    }

    @Test
    void readsTheSkyFromMetNorway() throws Exception {
        Map<String, Object> w = parse("partlycloudy_night", "2026-12-23T17:00:00Z", "2026-12-23T17:20:00Z");
        assertEquals("PARTLY", w.get("condition"));
        assertEquals(false, w.get("day"));
        assertEquals(12, w.get("tempC"));
        assertEquals("Partly cloudy", w.get("label"));
        assertEquals("MET Norway", w.get("credit"));

        assertEquals("RAIN", parse("lightrainshowers_day", "2026-12-23T05:00:00Z", "2026-12-23T05:10:00Z").get("condition"));
        assertEquals("Light rain showers", parse("lightrainshowers_day", "2026-12-23T05:00:00Z", "2026-12-23T05:10:00Z").get("label"));
        assertEquals("THUNDER", parse("heavyrainandthunder", "2026-12-23T05:00:00Z", "2026-12-23T05:10:00Z").get("condition"));
        assertEquals("SNOW", parse("snow", "2026-12-23T05:00:00Z", "2026-12-23T05:10:00Z").get("condition"));
        assertEquals("FOG", parse("fog", "2026-12-23T05:00:00Z", "2026-12-23T05:10:00Z").get("condition"));
        // No _day/_night in the symbol: 05:10 UTC is about 10:50 in Kathmandu, so day; 17:10 UTC is night.
        assertEquals(true, parse("cloudy", "2026-12-23T05:00:00Z", "2026-12-23T05:10:00Z").get("day"));
        assertEquals(false, parse("cloudy", "2026-12-23T17:00:00Z", "2026-12-23T17:10:00Z").get("day"));
    }

    @Test
    void refusesNonsenseCoordinates() {
        assertNull(new Weather(json).now(200, 85));
    }
}
