package np.groupexpenses.link;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.Setter;
import org.springframework.data.jpa.repository.JpaRepository;

import java.time.Instant;

/** A fetched link preview (title, description, picture), cached by the URL's SHA-256. ok = false: nothing to show. */
@Entity @Table(name = "link_preview") @Getter @Setter
public class LinkPreview {
    @Id
    private String urlHash;
    private String url;
    private String finalUrl;
    private String title;
    private String description;
    private String siteName;
    /** File name of the stored picture in the upload folder's link-previews directory. */
    private String imageFile;
    private String imageType;
    private boolean ok;
    private Instant fetchedAt;

    public interface Repo extends JpaRepository<LinkPreview, String> {}
}
