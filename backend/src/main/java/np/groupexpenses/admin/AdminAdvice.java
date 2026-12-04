package np.groupexpenses.admin;

import jakarta.servlet.http.HttpServletResponse;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.core.Ordered;
import org.springframework.core.annotation.Order;
import org.springframework.security.access.AccessDeniedException;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.ControllerAdvice;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.ModelAttribute;

import java.util.Map;

/** Shared model for every admin page (who is signed in, sidebar counts) and HTML error pages. */
@Slf4j
@ControllerAdvice(basePackageClasses = AdminAdvice.class)
@Order(Ordered.HIGHEST_PRECEDENCE)
@RequiredArgsConstructor
public class AdminAdvice {
    private final AdminQueries q;

    @ModelAttribute
    public void common(Model model) {
        Authentication auth = SecurityContextHolder.getContext().getAuthentication();
        if (auth != null && auth.getPrincipal() instanceof AdminPrincipal me) {
            model.addAttribute("me", me);
            if (me.isSmsSender()) return;
            model.addAttribute("badgeReports", q.count("select count(r) from ContentReport r where r.status in :s", Map.of("s", AdminReportsController.OPEN)));
            model.addAttribute("badgeTickets", q.count("select count(t) from SupportTicket t where t.status in :s", Map.of("s", AdminTicketsController.OPEN)));
        }
    }

    @ExceptionHandler(AdminNotFound.class)
    public String notFound(AdminNotFound e, Model model, HttpServletResponse res) {
        res.setStatus(404);
        model.addAttribute("title", "Not found");
        model.addAttribute("message", e.getMessage());
        return "admin/error";
    }

    @ExceptionHandler(AccessDeniedException.class)
    public String denied(Model model, HttpServletResponse res) {
        res.setStatus(403);
        model.addAttribute("title", "Not allowed");
        model.addAttribute("message", "Your role doesn't allow this. Ask a super admin.");
        return "admin/error";
    }

    @ExceptionHandler(IllegalArgumentException.class)
    public String bad(IllegalArgumentException e, Model model, HttpServletResponse res) {
        log.warn("Admin panel bad request: {}", e.getMessage());
        res.setStatus(400);
        model.addAttribute("title", "Check the request");
        model.addAttribute("message", "Something in that request isn't valid. Go back and try again.");
        return "admin/error";
    }

    @ExceptionHandler(Exception.class)
    public String unexpected(Exception e, Model model, HttpServletResponse res) {
        log.error("Admin panel error", e);
        res.setStatus(500);
        model.addAttribute("title", "Something went wrong");
        model.addAttribute("message", "Nothing was changed. Try again; if it keeps happening, check the server log.");
        return "admin/error";
    }
}
