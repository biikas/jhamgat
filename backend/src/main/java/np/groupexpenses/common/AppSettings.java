package np.groupexpenses.common;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.RequiredArgsConstructor;
import lombok.Setter;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

import java.time.Instant;
import java.util.LinkedHashMap;
import java.util.Map;

/**
 * Small settings changed from the admin panel. Today: which app versions are allowed. The app checks
 * /api/app/version at start and when it comes back to the front; below the minimum it must update, below the
 * latest it's offered the update.
 */
@Component
@RequiredArgsConstructor
public class AppSettings {
    public static final String MIN_VERSION = "app.minVersionCode", LATEST_VERSION = "app.latestVersionCode", UPDATE_MESSAGE = "app.updateMessage";
    public static final String STORE_URL = "https://play.google.com/store/apps/details?id=np.jhamgat.app";

    private final Repo repo;

    public String get(String key) {
        return repo.findById(key).map(Setting::getSettingValue).orElse(null);
    }

    public int getInt(String key) {
        try {
            String v = get(key);
            return v == null ? 0 : Integer.parseInt(v.trim());
        } catch (NumberFormatException e) {
            return 0;
        }
    }

    @Transactional
    public void set(String key, String value) {
        Setting s = repo.findById(key).orElseGet(() -> {
            Setting n = new Setting();
            n.setSettingKey(key);
            return n;
        });
        s.setSettingValue(value == null || value.isBlank() ? null : value.trim());
        s.setUpdatedAt(Instant.now());
        repo.save(s);
    }

    public Map<String, Object> version() {
        Map<String, Object> m = new LinkedHashMap<>();
        int min = getInt(MIN_VERSION), latest = Math.max(min, getInt(LATEST_VERSION));
        m.put("minVersionCode", min);
        m.put("latestVersionCode", latest);
        m.put("message", get(UPDATE_MESSAGE));
        m.put("storeUrl", STORE_URL);
        return m;
    }

    @RestController
    @RequiredArgsConstructor
    public static class VersionController {
        private final AppSettings settings;

        /** No sign-in needed: an outdated app must be told to update even before it can sign in. */
        @GetMapping("/api/app/version")
        public Map<String, Object> version() { return settings.version(); }
    }

    @Entity(name = "AppSetting")
    @Table(name = "app_setting")
    @Getter @Setter @NoArgsConstructor
    public static class Setting {
        @Id
        @Column(length = 60)
        private String settingKey;
        @Column(length = 500)
        private String settingValue;
        private Instant updatedAt;
    }

    public interface Repo extends JpaRepository<Setting, String> {}
}
