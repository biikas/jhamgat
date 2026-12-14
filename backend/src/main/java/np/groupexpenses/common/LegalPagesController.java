package np.groupexpenses.common;

import org.springframework.stereotype.Controller;
import org.springframework.web.bind.annotation.GetMapping;

/** Public pages linked from Google Play and the app: clean URLs for the static files in static/legal/. */
@Controller
public class LegalPagesController {
    @GetMapping({"/privacy", "/privacy-policy"})
    public String privacy() {
        return "forward:/legal/privacy.html";
    }

    @GetMapping({"/terms", "/terms-of-use"})
    public String terms() {
        return "forward:/legal/terms.html";
    }

    @GetMapping({"/child-safety", "/child-safety-standards"})
    public String childSafety() {
        return "forward:/legal/child-safety.html";
    }

    @GetMapping({"/delete-account", "/account-deletion"})
    public String deleteAccount() {
        return "forward:/legal/delete-account.html";
    }
}
