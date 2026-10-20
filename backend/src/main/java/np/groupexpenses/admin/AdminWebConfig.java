package np.groupexpenses.admin;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import lombok.RequiredArgsConstructor;
import np.groupexpenses.admin.AdminRepos.AdminUserRepository;
import org.springframework.context.annotation.Configuration;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.web.servlet.HandlerInterceptor;
import org.springframework.web.servlet.config.annotation.InterceptorRegistry;
import org.springframework.web.servlet.config.annotation.WebMvcConfigurer;

/**
 * Re-checks the admin account on every page: a deactivated account is signed out at once, and an account
 * with a temporary password can only reach the "choose a new password" page.
 */
@Configuration
@RequiredArgsConstructor
public class AdminWebConfig implements WebMvcConfigurer {
    private final AdminUserRepository admins;

    @Override
    public void addInterceptors(InterceptorRegistry registry) {
        registry.addInterceptor(new HandlerInterceptor() {
            @Override
            public boolean preHandle(HttpServletRequest req, HttpServletResponse res, Object handler) throws Exception {
                Authentication auth = SecurityContextHolder.getContext().getAuthentication();
                if (auth == null || !(auth.getPrincipal() instanceof AdminPrincipal p)) return true;
                AdminUser u = admins.findById(p.id()).orElse(null);
                if (u == null || !u.isActive() || !u.getRole().equals(p.role())) {
                    // Role changes also need a fresh sign-in so permissions are never stale.
                    SecurityContextHolder.clearContext();
                    if (req.getSession(false) != null) req.getSession(false).invalidate();
                    res.sendRedirect(req.getContextPath() + "/admin/login?error=changed");
                    return false;
                }
                if (u.isMustChangePassword()) {
                    res.sendRedirect(req.getContextPath() + "/admin/account/password");
                    return false;
                }
                return true;
            }
        }).addPathPatterns("/admin", "/admin/**")
                .excludePathPatterns("/admin/login", "/admin/logout", "/admin/assets/**", "/admin/account/password");
    }
}
