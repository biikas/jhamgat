package np.groupexpenses.admin;

import org.springframework.security.core.GrantedAuthority;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.security.core.userdetails.UserDetails;

import java.util.Collection;
import java.util.List;

/** The signed-in admin, as Spring Security sees them. Authorities: ROLE_SUPER_ADMIN, ROLE_SUPPORT or ROLE_SMS_SENDER. */
public record AdminPrincipal(Long id, String username, String displayName, String passwordHash, String role,
                             boolean active, boolean locked) implements UserDetails {

    static AdminPrincipal of(AdminUser u) {
        return new AdminPrincipal(u.getId(), u.getUsername(), u.getDisplayName(), u.getPasswordHash(), u.getRole(),
                u.isActive(), u.isLocked());
    }

    @Override public Collection<? extends GrantedAuthority> getAuthorities() { return List.of(new SimpleGrantedAuthority("ROLE_" + role)); }
    @Override public String getPassword() { return passwordHash; }
    @Override public String getUsername() { return username; }
    @Override public boolean isAccountNonLocked() { return !locked; }
    @Override public boolean isEnabled() { return active; }

    public boolean isSuperAdmin() { return AdminUser.SUPER_ADMIN.equals(role); }

    public boolean isSmsSender() { return AdminUser.SMS_SENDER.equals(role); }
}
