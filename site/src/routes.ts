export const CONTACT_EMAIL = "me@duyet.net";
export const APP_STORE_ID = "6841496062";
// Country-neutral, so Apple sends each visitor to their own storefront.
export const APP_STORE_URL = `https://apps.apple.com/app/id${APP_STORE_ID}`;
export const SITE_URL = "https://shott.duyet.net";

export type RouteMeta = { path: string; file: string; title: string; description: string };

export const routes: RouteMeta[] = [
  {
    path: "/",
    file: "index.html",
    title: "Shott: Screenshot Editor to Blur, Redact and Beautify",
    description: "Shott is an iPhone screenshot editor. It hides emails and card numbers on open, blurs or redacts the rest, adds text, arrows and a backdrop, and copies.",
  },
  {
    path: "/pricing/",
    file: "pricing/index.html",
    title: "Shott pricing",
    description: "Shott is free. There is no subscription, no in-app purchase and no watermark. Every tool and backdrop is included.",
  },
  {
    path: "/docs/",
    file: "docs/index.html",
    title: "Shott docs",
    description: "How to open a screenshot, hide private details and copy the result. No account.",
  },
  {
    path: "/changelog/",
    file: "changelog/index.html",
    title: "Shott changelog",
    description: "Recent Shott releases for iPhone and iPad.",
  },
  {
    path: "/support/",
    file: "support/index.html",
    title: "Shott support: screenshot editor for iPhone",
    description: "Answers and contact for Shott, the iPhone screenshot editor that blurs, redacts and adds text, arrows and backdrops.",
  },
  {
    path: "/privacy/",
    file: "privacy/index.html",
    title: "Shott privacy policy",
    description: "Images stay on your iPhone. Shott counts only anonymous usage, with Google Analytics and PostHog, and you can turn that off. The website counts visits.",
  },
  {
    path: "/terms/",
    file: "terms/index.html",
    title: "Shott terms of use",
    description: "Terms of use for Shott, the iPhone screenshot editor that blurs, redacts and adds backdrops.",
  },
];

export const notFound: RouteMeta = {
  path: "/404",
  file: "404.html",
  title: "Page not found: Shott",
  description: "This page does not exist.",
};
