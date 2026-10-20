package np.groupexpenses;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.data.jpa.repository.config.EnableJpaRepositories;
import org.springframework.scheduling.annotation.EnableScheduling;

@SpringBootApplication
@EnableScheduling
@EnableJpaRepositories(considerNestedRepositories = true)
public class GroupExpensesApplication {
    public static void main(String[] args) {
        // Local `java -jar` / `mvn spring-boot:run` default to the dev profile (H2 + demo data).
        // Deployed instances set SPRING_PROFILES_ACTIVE=prod; inside Tomcat the default is prod (ServletInitializer).
        SpringApplication app = new SpringApplication(GroupExpensesApplication.class);
        app.setDefaultProperties(java.util.Map.of("spring.profiles.default", "dev"));
        app.run(args);
    }
}
