package np.groupexpenses.admin;

import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import np.groupexpenses.admin.AdminRepos.AdminUserRepository;
import np.groupexpenses.common.Hashing;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Component;

/**
 * First start only (no admin accounts yet): creates one super admin. The password comes from
 * {@code app.admin.bootstrap-password}, or is generated and written once to the log. Either way it must be
 * changed at first sign-in. Further admins are created in the panel.
 */
@Slf4j
@Component
@RequiredArgsConstructor
public class AdminBootstrap implements ApplicationRunner {
    private final AdminUserRepository admins;
    private final PasswordEncoder encoder;
    private final AdminAuditService audit;

    @Value("${app.admin.bootstrap-username:admin}")
    private String username;
    @Value("${app.admin.bootstrap-password:}")
    private String password;

    @Override
    public void run(ApplicationArguments args) {
        if (admins.count() > 0) return;
        boolean generated = password == null || password.isBlank();
        String pw = generated ? Hashing.randomCode(14) : password;
        AdminUser u = new AdminUser();
        u.setUsername(username.trim().toLowerCase());
        u.setDisplayName("Administrator");
        u.setRole(AdminUser.SUPER_ADMIN);
        u.setPasswordHash(encoder.encode(pw));
        u.setMustChangePassword(true);
        admins.save(u);
        audit.log(null, "system", "ADMIN_CREATED", "ADMIN", u.getId(), "First super admin created at startup");
        if (generated) {
            log.warn("Admin panel: created super admin '{}' with one-time password {} (must be changed at first sign-in).", u.getUsername(), pw);
        } else {
            log.warn("Admin panel: created super admin '{}' with the configured bootstrap password (must be changed at first sign-in).", u.getUsername());
        }
    }
}
