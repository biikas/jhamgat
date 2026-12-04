package np.groupexpenses.admin;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.admin.AdminRepos.AdminUserRepository;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.core.annotation.Order;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.http.SessionCreationPolicy;
import org.springframework.security.core.userdetails.UserDetailsService;
import org.springframework.security.core.userdetails.UsernameNotFoundException;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.security.web.SecurityFilterChain;
import org.springframework.security.web.header.writers.ReferrerPolicyHeaderWriter;

/**
 * Two independent security setups:
 * <ul>
 *   <li>{@code /admin/**}: session sign-in with an admin account, CSRF protection, strict headers.</li>
 *   <li>Everything else (the app API): untouched by Spring Security. The API authenticates bearer tokens
 *       itself in {@code AuthInterceptor}, has no cookies and therefore no CSRF exposure.</li>
 * </ul>
 */
@Configuration
@RequiredArgsConstructor
public class AdminSecurityConfig {

    @Bean
    @Order(1)
    SecurityFilterChain adminChain(HttpSecurity http, AdminLoginEvents events) throws Exception {
        http.securityMatcher("/admin", "/admin/**")
                .authorizeHttpRequests(a -> a
                        .requestMatchers("/admin/login", "/admin/assets/**").permitAll()
                        .requestMatchers("/admin/admins/**").hasRole(AdminUser.SUPER_ADMIN)
                        // SMS senders reach the SMS pages and their own password, nothing else.
                        .requestMatchers("/admin/sms", "/admin/sms/**", "/admin/account/**")
                        .hasAnyRole(AdminUser.SUPER_ADMIN, AdminUser.SUPPORT, AdminUser.SMS_SENDER)
                        .anyRequest().hasAnyRole(AdminUser.SUPER_ADMIN, AdminUser.SUPPORT))
                .exceptionHandling(e -> e.accessDeniedHandler((req, res, ex) -> {
                    var auth = org.springframework.security.core.context.SecurityContextHolder.getContext().getAuthentication();
                    if (auth != null && auth.getPrincipal() instanceof AdminPrincipal p && p.isSmsSender()) {
                        res.sendRedirect(req.getContextPath() + "/admin/sms");
                    } else {
                        res.sendError(403);
                    }
                }))
                .formLogin(f -> f.loginPage("/admin/login").loginProcessingUrl("/admin/login")
                        .successHandler(events).failureHandler(events).permitAll())
                .logout(l -> l.logoutUrl("/admin/logout").logoutSuccessUrl("/admin/login?signedOut")
                        .deleteCookies("JSESSIONID"))
                .sessionManagement(s -> s.sessionFixation(f -> f.changeSessionId()))
                .headers(h -> h
                        .frameOptions(f -> f.deny())
                        .contentSecurityPolicy(c -> c.policyDirectives(
                                "default-src 'self'; img-src 'self' data:; style-src 'self'; script-src 'self'; form-action 'self'; frame-ancestors 'none'"))
                        .referrerPolicy(r -> r.policy(ReferrerPolicyHeaderWriter.ReferrerPolicy.SAME_ORIGIN)));
        return http.build();
    }

    @Bean
    @Order(2)
    SecurityFilterChain apiChain(HttpSecurity http) throws Exception {
        http.securityMatcher("/**")
                .authorizeHttpRequests(a -> a.anyRequest().permitAll())
                .csrf(c -> c.disable())
                .requestCache(r -> r.disable())
                .sessionManagement(s -> s.sessionCreationPolicy(SessionCreationPolicy.STATELESS))
                .formLogin(f -> f.disable())
                .httpBasic(b -> b.disable())
                .logout(l -> l.disable());
        return http.build();
    }

    @Bean
    PasswordEncoder passwordEncoder() {
        return new BCryptPasswordEncoder(12);
    }

    @Bean
    UserDetailsService adminUserDetails(AdminUserRepository admins) {
        return username -> admins.findByUsernameIgnoreCase(username == null ? "" : username.trim())
                .map(AdminPrincipal::of)
                .orElseThrow(() -> new UsernameNotFoundException("No such admin"));
    }
}
