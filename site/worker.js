// Serves the built site, and relays /ingest/* to PostHog so the site's own analytics reach it: blockers that drop
// requests to posthog.com do not drop requests to shott.duyet.net. Cookies never go along (the site sets none).
const EVENTS = "us.i.posthog.com";
const SCRIPTS = "us-assets.i.posthog.com";

export function ingestTarget(url) {
  const path = url.pathname.slice("/ingest".length) || "/";
  const host = path.startsWith("/static/") || path.startsWith("/array/") ? SCRIPTS : EVENTS;
  let target;
  try {
    target = new URL(path + url.search, "https://" + host);
  } catch {
    return null;
  }
  if (target.protocol !== "https:" || target.host !== host || target.username || target.password) return null;
  return target;
}

// A page's markdown twin. "/" is /index.md. Other HTML routes are the same path with .md.
export function markdownPath(pathname) {
  if (pathname === "/" || pathname === "/index.html") return "/index.md";
  if (pathname.endsWith(".md")) return pathname;
  return pathname.replace(/\/$/, "") + ".md";
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (url.pathname.startsWith("/ingest/")) {
      const target = ingestTarget(url);
      if (target === null) return new Response("Not found", { status: 404 });
      const headers = new Headers(request.headers);
      headers.delete("cookie");
      const hasBody = request.method !== "GET" && request.method !== "HEAD";
      return fetch(target, { method: request.method, headers, body: hasBody ? request.body : undefined, redirect: "manual" });
    }
    if (url.pathname === "/llms.txt") {
      const file = await env.ASSETS.fetch(request);
      const headers = new Headers(file.headers);
      headers.set("content-type", "text/plain; charset=utf-8");
      return new Response(file.body, { status: file.status, headers });
    }
    const accept = request.headers.get("accept") || "";
    const wantsMarkdown = request.method === "GET" && (url.pathname.endsWith(".md") || accept.includes("text/markdown"));
    if (wantsMarkdown) {
      const path = markdownPath(url.pathname);
      const file = await env.ASSETS.fetch(new Request(new URL(path, url.origin), { method: "GET" }));
      if (file.ok) {
        const headers = new Headers(file.headers);
        headers.set("content-type", "text/markdown; charset=utf-8");
        headers.set("vary", "Accept");
        return new Response(file.body, { status: 200, headers });
      }
    }
    const page = await env.ASSETS.fetch(request);
    const headers = new Headers(page.headers);
    headers.set("vary", "Accept");
    return new Response(page.body, { status: page.status, headers });
  },
};
