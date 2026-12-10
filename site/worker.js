// Serves the built site, and relays /ingest/* to PostHog so the site's own analytics reach it: blockers that drop
// requests to posthog.com do not drop requests to shott.duyet.net. Cookies never go along (the site sets none).
const EVENTS = "us.i.posthog.com";
const SCRIPTS = "us-assets.i.posthog.com";

export function ingestTarget(url) {
  const path = url.pathname.slice("/ingest".length) || "/";
  const host = path.startsWith("/static/") || path.startsWith("/array/") ? SCRIPTS : EVENTS;
  return new URL(path + url.search, "https://" + host);
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (!url.pathname.startsWith("/ingest/")) return env.ASSETS.fetch(request);
    const headers = new Headers(request.headers);
    headers.delete("cookie");
    const hasBody = request.method !== "GET" && request.method !== "HEAD";
    return fetch(ingestTarget(url), { method: request.method, headers, body: hasBody ? request.body : undefined, redirect: "manual" });
  },
};
