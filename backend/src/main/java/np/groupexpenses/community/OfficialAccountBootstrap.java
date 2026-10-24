package np.groupexpenses.community;

import lombok.RequiredArgsConstructor;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.stereotype.Component;

/** Makes sure the official Jhamgat account exists, so the feed and the admin panel can use it straight away. */
@Component
@RequiredArgsConstructor
public class OfficialAccountBootstrap implements ApplicationRunner {
    private final CommunityService community;

    @Override
    public void run(ApplicationArguments args) {
        community.officialAccount();
    }
}
