# jhamgat.com

The official Jhamgat website: a separate Next.js app on the same server and database as the API.

- **Content** comes from the `site_block` table, edited in the admin panel under **Website** (one section per block;
  definitions and launch copy in `backend/.../site/SiteContent.java`). Pages refresh every 30 s.
- **News** = the official Jhamgat account's public posts (Admin → Community → Post as Jhamgat), through the
  `site_news` / `site_news_image` views (`db/views.sql`). The site's MySQL user (`jhamgat_site`) can read only
  `site_block` and those views.
- `/privacy`, `/terms`, `/delete-account` are proxied to the API's own pages.

## Run

    npm install
    npm run dev                      # http://localhost:3100 (needs DATABASE_URL in .env.local, see .env.example)
    npm run build && deploy/deploy.sh   # standalone build → ~/jhamgat-site on the server, run by pm2

On the server it listens on 127.0.0.1:3100; Cloudflare Tunnel publishes it as https://jhamgat.com.
