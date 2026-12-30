package np.groupexpenses.today;

import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Test;

import java.util.List;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.*;

class TodayControllerTest {
    @Test
    @SuppressWarnings("unchecked")
    void takesTheLatestDayInRemittanceOrder() throws Exception {
        String body = """
            {"data":{"payload":[
              {"date":"2026-12-22","rates":[{"currency":{"iso3":"USD","name":"U.S. Dollar","unit":1},"buy":"148.00","sell":"148.60"}]},
              {"date":"2026-12-23","rates":[
                {"currency":{"iso3":"INR","name":"Indian Rupee","unit":100},"buy":"160.00","sell":"160.15"},
                {"currency":{"iso3":"CHF","name":"Swiss Franc","unit":1},"buy":"170","sell":"171"},
                {"currency":{"iso3":"USD","name":"U.S. Dollar","unit":1},"buy":"148.17","sell":"148.77"},
                {"currency":{"iso3":"KRW","name":"Korean Won","unit":100},"buy":"10.9","sell":"10.99"}]}]}}""";
        Map<String, Object> out = TodayController.parse(new ObjectMapper().readTree(body));
        assertEquals("2026-12-23", out.get("date"));
        List<Map<String, Object>> rates = (List<Map<String, Object>>) out.get("rates");
        assertEquals(List.of("USD", "INR", "KRW"), rates.stream().map(r -> r.get("code")).toList());
        assertEquals(148.77, rates.get(0).get("sell"));
        assertEquals(100, rates.get(1).get("unit"));
    }
}
