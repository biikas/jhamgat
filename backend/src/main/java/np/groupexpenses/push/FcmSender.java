package np.groupexpenses.push;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.google.auth.oauth2.GoogleCredentials;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

import java.io.FileInputStream;
import java.io.InputStream;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.Duration;
import java.util.List;
import java.util.Map;

/**
 * Sends one message through Firebase Cloud Messaging (HTTP v1 API) with a service-account key.
 * Without a key file (app.push.fcm-credentials), push is simply off and the in-app Activity feed still works.
 */
@Slf4j
@Component
public class FcmSender {
    public enum Result { SENT, UNREGISTERED, FAILED, DISABLED }

    private final ObjectMapper json = new ObjectMapper();
    private final HttpClient http = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(10)).build();
    private final GoogleCredentials credentials;
    private final String projectId;

    public FcmSender(@Value("${app.push.fcm-credentials:}") String credentialsFile) {
        GoogleCredentials c = null;
        String p = null;
        if (credentialsFile != null && !credentialsFile.isBlank()) {
            try {
                p = json.readTree(Files.readString(Path.of(credentialsFile))).path("project_id").asText(null);
                try (InputStream in = new FileInputStream(credentialsFile)) {
                    c = GoogleCredentials.fromStream(in).createScoped(List.of("https://www.googleapis.com/auth/firebase.messaging"));
                }
                log.info("Push notifications enabled (Firebase project {})", p);
            } catch (Exception e) {
                log.error("Push notifications disabled: can't read Firebase key {}: {}", credentialsFile, e.getMessage());
                c = null;
            }
        } else {
            log.info("Push notifications disabled: app.push.fcm-credentials is not set");
        }
        this.credentials = c;
        this.projectId = p;
    }

    public boolean isEnabled() {
        return credentials != null && projectId != null;
    }

    /** message = the FCM "message" object without the token; this adds it. */
    public Result send(String token, Map<String, Object> message) {
        if (!isEnabled()) return Result.DISABLED;
        try {
            credentials.refreshIfExpired();
            Map<String, Object> m = new java.util.LinkedHashMap<>(message);
            m.put("token", token);
            String body = json.writeValueAsString(Map.of("message", m));
            HttpRequest req = HttpRequest.newBuilder(URI.create("https://fcm.googleapis.com/v1/projects/" + projectId + "/messages:send"))
                    .timeout(Duration.ofSeconds(15))
                    .header("Authorization", "Bearer " + credentials.getAccessToken().getTokenValue())
                    .header("Content-Type", "application/json; charset=UTF-8")
                    .POST(HttpRequest.BodyPublishers.ofString(body))
                    .build();
            HttpResponse<String> res = http.send(req, HttpResponse.BodyHandlers.ofString());
            if (res.statusCode() == 200) return Result.SENT;
            JsonNode err = json.readTree(res.body()).path("error");
            String status = err.path("status").asText("");
            String detail = err.path("details").toString();
            if (res.statusCode() == 404 || "NOT_FOUND".equals(status) || detail.contains("UNREGISTERED")
                    || (res.statusCode() == 400 && detail.contains("registration token"))) {
                return Result.UNREGISTERED;
            }
            log.warn("FCM send failed: HTTP {} {}", res.statusCode(), err.path("message").asText(""));
            return Result.FAILED;
        } catch (Exception e) {
            log.warn("FCM send failed: {}", e.getMessage());
            return Result.FAILED;
        }
    }
}
