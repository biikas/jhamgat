package np.groupexpenses.admin;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import lombok.RequiredArgsConstructor;
import np.groupexpenses.admin.AdminRepos.AdminUserRepository;
import org.springframework.security.authentication.DisabledException;
import org.springframework.security.authentication.LockedException;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.AuthenticationException;
import org.springframework.security.web.authentication.AuthenticationFailureHandler;
import org.springframework.security.web.authentication.AuthenticationSuccessHandler;
import org.springframework.stereotype.Component;

import java.io.IOException;
import java.time.Duration;
import java.time.Instant;

/** Sign-in bookkeeping: lockout after repeated failures, last sign-in time, audit entries. */
@Component
@RequiredArgsConstructor
public class AdminLoginEvents implements AuthenticationSuccessHandler, AuthenticationFailureHandler {
    static final int MAX_FAILURES = 5;
    static final Duration LOCK_FOR = Duration.ofMinutes(15);

    private final AdminUserRepository admins;
    private final AdminAuditService audit;

    @Override
    public void onAuthenticationSuccess(HttpServletRequest req, HttpServletResponse res, Authentication auth) throws IOException {
        AdminPrincipal p = (AdminPrincipal) auth.getPrincipal();
        AdminUser u = admins.findById(p.id()).orElseThrow();
        u.setFailedAttempts(0);
        u.setLockedUntil(null);
        u.setLastLoginAt(Instant.now());
        admins.save(u);
        audit.log(u.getId(), u.getUsername(), "SIGN_IN", "ADMIN", u.getId(), null);
        res.sendRedirect(req.getContextPath() + (u.isMustChangePassword() ? "/admin/account/password" : "/admin"));
    }

    @Override
    public void onAuthenticationFailure(HttpServletRequest req, HttpServletResponse res, AuthenticationException e) throws IOException {
        String username = req.getParameter("username") == null ? "" : req.getParameter("username").trim();
        String reason = e instanceof LockedException ? "locked" : e instanceof DisabledException ? "disabled" : "bad";
        admins.findByUsernameIgnoreCase(username).ifPresent(u -> {
            if (!(e instanceof LockedException) && !(e instanceof DisabledException)) {
                u.setFailedAttempts(u.getFailedAttempts() + 1);
                if (u.getFailedAttempts() >= MAX_FAILURES) {
                    u.setLockedUntil(Instant.now().plus(LOCK_FOR));
                    u.setFailedAttempts(0);
                }
                admins.save(u);
            }
            audit.log(u.getId(), u.getUsername(), "SIGN_IN_FAILED", "ADMIN", u.getId(), reason);
        });
        res.sendRedirect(req.getContextPath() + "/admin/login?error=" + reason);
    }
}
