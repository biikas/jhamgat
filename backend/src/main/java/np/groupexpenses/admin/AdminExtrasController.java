package np.groupexpenses.admin;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.common.AppSettings;
import np.groupexpenses.premium.PremiumService;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

/** Extras everyone gets (chat effects, friend nudges): how many a day. Premium is retired, so these are free for all. */
@Controller
@RequestMapping("/admin/extras")
@RequiredArgsConstructor
public class AdminExtrasController {
    private final PremiumService premium;
    private final AppSettings settings;
    private final AdminAuditService audit;

    @GetMapping
    public String page(Model model) {
        model.addAttribute("effectsPerDay", premium.setting(PremiumService.EFFECTS_PER_DAY, 5));
        model.addAttribute("nudgesPerDay", premium.setting(PremiumService.NUDGES_PER_DAY, 5));
        model.addAttribute("adsOn", premium.adsOn());
        return "admin/extras";
    }

    /** Ads on or off in every app (they hide on the next app open or refresh). */
    @PostMapping("/ads")
    public String ads(@RequestParam boolean on, RedirectAttributes flash) {
        settings.set(PremiumService.ADS, String.valueOf(on));
        audit.log("ADS_" + (on ? "ON" : "OFF"), "Settings", null, "Ads " + (on ? "on" : "off"));
        flash.addFlashAttribute("ok", on ? "Ads are on." : "Ads are off. They disappear from the apps on the next refresh.");
        return "redirect:/admin/extras";
    }

    @PostMapping
    public String save(@RequestParam int effectsPerDay, @RequestParam int nudgesPerDay, RedirectAttributes flash) {
        if (effectsPerDay < 1 || effectsPerDay > 100 || nudgesPerDay < 1 || nudgesPerDay > 100) {
            flash.addFlashAttribute("error", "Pick a number from 1 to 100.");
            return "redirect:/admin/extras";
        }
        settings.set(PremiumService.EFFECTS_PER_DAY, String.valueOf(effectsPerDay));
        settings.set(PremiumService.NUDGES_PER_DAY, String.valueOf(nudgesPerDay));
        audit.log("EXTRAS_LIMITS", "Settings", null, effectsPerDay + " effects, " + nudgesPerDay + " nudges a day");
        flash.addFlashAttribute("ok", "Saved.");
        return "redirect:/admin/extras";
    }
}
