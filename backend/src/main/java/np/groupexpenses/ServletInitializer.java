package np.groupexpenses;

import jakarta.servlet.ServletContext;
import jakarta.servlet.ServletContextEvent;
import jakarta.servlet.ServletContextListener;
import jakarta.servlet.ServletException;
import org.springframework.boot.builder.SpringApplicationBuilder;
import org.springframework.boot.web.servlet.support.SpringBootServletInitializer;

import java.sql.Driver;
import java.sql.DriverManager;
import java.util.Collections;

/**
 * Entry point when the WAR is deployed to an external Tomcat (10.1+).
 * Defaults to the "prod" profile there, so a missing setting fails loudly instead of
 * silently starting the dev profile (H2 file, demo data, sign-in codes in responses).
 */
public class ServletInitializer extends SpringBootServletInitializer {

    @Override
    protected SpringApplicationBuilder configure(SpringApplicationBuilder builder) {
        return builder.sources(GroupExpensesApplication.class).properties("spring.profiles.default=prod");
    }

    @Override
    public void onStartup(ServletContext servletContext) throws ServletException {
        // Registered before Spring's own listener, so Tomcat runs it last on undeploy: after the
        // connection pool has closed.
        servletContext.addListener(new JdbcCleanupListener());
        super.onStartup(servletContext);
    }

    /** Stops the MySQL driver's background thread and deregisters drivers this WAR loaded, so redeploys don't leak memory. */
    static class JdbcCleanupListener implements ServletContextListener {
        @Override
        public void contextDestroyed(ServletContextEvent event) {
            ClassLoader webapp = Thread.currentThread().getContextClassLoader();
            for (Driver d : Collections.list(DriverManager.getDrivers())) {
                if (d.getClass().getClassLoader() == webapp) {
                    try {
                        DriverManager.deregisterDriver(d);
                    } catch (Exception ignored) {
                        // Best effort during shutdown.
                    }
                }
            }
            try {
                Class.forName("com.mysql.cj.jdbc.AbandonedConnectionCleanupThread", false, webapp)
                        .getMethod("checkedShutdown").invoke(null);
            } catch (ClassNotFoundException ignored) {
                // MySQL driver not on the classpath (e.g. H2-only build).
            } catch (Exception e) {
                event.getServletContext().log("Could not stop MySQL cleanup thread", e);
            }
        }
    }
}
