// Yaap's site on Cloudflare: site/ deployed as an assets-only Worker with `cf deploy ./site`
// (site/README.md, Publishing). No build step and no server code: Cloudflare serves the files.
import { defineConfig } from "cf/config";

export default defineConfig({
  worker: {
    name: "yaap-site",
    compatibilityDate: "2026-11-29",
    // Bought through Cloudflare Registrar in the same account: a deploy publishes the site here
    // and creates the DNS records itself.
    domains: ["getyaap.com"],
    assets: {
      // /tour serves tour.html; /tour.html and /tour/ redirect to /tour.
      htmlHandling: "auto-trailing-slash",
      // An address that matches no file gets 404.html, with a 404 status.
      notFoundHandling: "404-page",
    },
  },
});
