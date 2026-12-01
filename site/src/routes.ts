export const CONTACT_EMAIL = "me@duyet.net";
export const TESTFLIGHT_URL = "https://testflight.apple.com/join/6Abrt6K6";
export const SITE_URL = "https://shott.duyet.net";

export type RouteMeta = { path: string; file: string; title: string; description: string };

export const routes: RouteMeta[] = [
  {
    path: "/",
    file: "index.html",
    title: "Shott: backdrops for your screenshots",
    description: "Open your latest screenshot, add a backdrop, and copy it. Shott runs on your iPhone and collects no data.",
  },
  {
    path: "/support/",
    file: "support/index.html",
    title: "Shott support",
    description: "Answers and contact for Shott, the iPhone screenshot backdrop app.",
  },
  {
    path: "/privacy/",
    file: "privacy/index.html",
    title: "Shott privacy policy",
    description: "Shott collects no data. Images stay on your iPhone.",
  },
  {
    path: "/terms/",
    file: "terms/index.html",
    title: "Shott terms of use",
    description: "Terms of use for Shott, the iPhone screenshot backdrop app.",
  },
];

export const notFound: RouteMeta = {
  path: "/404",
  file: "404.html",
  title: "Page not found: Shott",
  description: "This page does not exist.",
};
