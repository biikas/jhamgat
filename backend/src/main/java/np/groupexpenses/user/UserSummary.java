package np.groupexpenses.user;

/** How a person appears to others: name, initials, (optional) profile photo, and a verified tick. */
public record UserSummary(Long id, String name, String initials, Long avatarFileId, boolean verified, boolean official, String frame, String nameStyle, boolean pro, String aura) {
    public static UserSummary of(User u) {
        String n = u.getName();
        String[] parts = n.trim().split("\\s+");
        String initials = parts.length >= 2
                ? ("" + parts[0].charAt(0) + parts[parts.length - 1].charAt(0))
                : n.substring(0, Math.min(2, n.length()));
        return new UserSummary(u.getId(), n, initials.toUpperCase(), u.getDeletedAt() == null ? u.getAvatarFileId() : null,
                u.isVerified() && u.getDeletedAt() == null, u.isOfficial(),
                u.getDeletedAt() == null ? u.getAvatarFrame() : null, u.getDeletedAt() == null ? u.getNameStyle() : null,
                false, u.getDeletedAt() == null ? u.getAvatarAura() : null);
    }
}
