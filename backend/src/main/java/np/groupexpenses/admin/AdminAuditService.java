package np.groupexpenses.admin;

import jakarta.servlet.http.HttpServletRequest;
import lombok.RequiredArgsConstructor;
import np.groupexpenses.admin.AdminRepos.AdminAuditRepository;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.stereotype.Service;
import org.springframework.web.context.request.RequestContextHolder;
import org.springframework.web.context.request.ServletRequestAttributes;

@Service
@RequiredArgsConstructor
public class AdminAuditService {
    private final AdminAuditRepository audit;

    /** Records an action by the signed-in admin. */
    public void log(String action, String targetType, Long targetId, String detail) {
        Authentication auth = SecurityContextHolder.getContext().getAuthentication();
        AdminPrincipal p = auth != null && auth.getPrincipal() instanceof AdminPrincipal a ? a : null;
        log(p == null ? null : p.id(), p == null ? "anonymous" : p.getUsername(), action, targetType, targetId, detail);
    }

    public void log(Long adminId, String username, String action, String targetType, Long targetId, String detail) {
        AdminAudit a = new AdminAudit();
        a.setAdminId(adminId);
        a.setAdminUsername(username == null ? "unknown" : truncate(username, 50));
        a.setAction(action);
        a.setTargetType(targetType);
        a.setTargetId(targetId);
        a.setDetail(truncate(detail, 1000));
        a.setIp(clientIp());
        audit.save(a);
    }

    private static String clientIp() {
        if (!(RequestContextHolder.getRequestAttributes() instanceof ServletRequestAttributes attrs)) return null;
        HttpServletRequest req = attrs.getRequest();
        return truncate(req.getRemoteAddr(), 64);
    }

    private static String truncate(String s, int n) {
        return s == null || s.length() <= n ? s : s.substring(0, n);
    }
}
