// Run after `npm run build`: checks the prerendered pages in dist/.
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import path from "node:path";
import test from "node:test";

const dist = path.resolve(import.meta.dirname, "..", "dist");
const page = (file) => readFile(path.join(dist, file), "utf8");
const LISTING = "https://apps.apple.com/app/id6841496062";

test("the home page links the live App Store listing with Apple's badge", async () => {
  const html = await page("index.html");
  assert.match(html, new RegExp(`<a href="${LISTING}"[^>]*><img src="/badges/download-on-the-app-store.svg`));
});

test("the QR code is desktop only", async () => {
  const html = await page("index.html");
  assert.match(html, /class="[^"]*max-sm:hidden [^"]*\[@media\(hover:none\)\]:hidden[^"]*"[^>]*><img src="\/app-store-qr.svg"/);
});

const pages = [
  "index.html",
  "pricing/index.html",
  "docs/index.html",
  "changelog/index.html",
  "support/index.html",
  "privacy/index.html",
  "terms/index.html",
  "404.html",
];

test("the Safari banner carries the app id on every page", async () => {
  for (const file of ["index.html", "support/index.html", "privacy/index.html", "404.html", "pricing/index.html", "docs/index.html"]) {
    assert.match(await page(file), /<meta name="apple-itunes-app" content="app-id=6841496062"/, file);
  }
});

test("no page presents the app as a beta", async () => {
  for (const file of ["index.html", "support/index.html"]) {
    assert.doesNotMatch(await page(file), /testflight|beta/i, file);
  }
});

test("the launch film plays with English captions, and phones get the vertical cut", async () => {
  const html = await page("index.html");
  assert.match(html, /<video[^>]*poster="\/film\/poster-16x9.jpg"[^>]*><source src="\/film\/shott-launch-16x9.mp4" type="video\/mp4"\/?><track kind="captions" src="\/film\/shott-launch-16x9.vtt"/);
  assert.match(html, /sm:hidden"><video[^>]*poster="\/film\/poster-9x16.jpg"[^>]*><source src="\/film\/shott-launch-9x16.mp4"/);
  const vtt = await readFile(path.join(dist, "film", "shott-launch-16x9.vtt"), "utf8");
  assert.match(vtt, /^WEBVTT\n\n1\n00:00:\d\d\.\d{3} --> /);
});

test("every page loads Google Tag Manager after consent defaults with ads denied", async () => {
  for (const file of pages) {
    const html = await page(file);
    const consent = html.indexOf('gtag("consent", "default"');
    const tagManager = html.indexOf("googletagmanager.com/gtm.js");
    assert.ok(consent > 0 && tagManager > consent, `${file}: consent defaults come before the container`);
    assert.match(html, /analytics_storage: "denied", region: \[[^\]]*"DE"[^\]]*"GB"[^\]]*\]/, file);
    assert.match(html, /ad_storage: "denied", ad_user_data: "denied", ad_personalization: "denied"/, file);
    assert.match(html, /"dataLayer", "GTM-MQ5C3FZF"/, file);
  }
});

test("every page loads PostHog with no cookies and tags website events", async () => {
  for (const file of pages) {
    const html = await page(file);
    assert.match(html, /posthog.init\("phc_[A-Za-z0-9]+", \{[^}]*persistence: "memory"[^}]*disable_session_recording: true/, file);
    assert.match(html, /api_host: "https:\/\/shott.duyet.net\/ingest"/, file);
    assert.match(html, /posthog.register\(\{ product: "shott", surface: "website" \}\)/, file);
    assert.match(html, /posthog.capture\("app_store_click"/, file);
    assert.match(html, /posthog.capture\("video_start"/, file);
  }
});

test("the QR asset encodes the listing url on a white background", async () => {
  const svg = await readFile(path.join(dist, "app-store-qr.svg"), "utf8");
  assert.match(svg, /<path fill="#ffffff" d="M0 0h37v37H0z"\/>/);
  assert.match(svg, /<desc>https:\/\/apps\.apple\.com\/app\/id6841496062<\/desc>/);
});

test("the privacy page names both analytics services in the app section", async () => {
  const html = await page("privacy/index.html");
  const app = html.split("Anonymous usage and crash reports")[1]?.split("This website")[0] ?? "";
  assert.match(app, /Google Analytics for Firebase/);
  assert.match(app, /PostHog/);
  assert.doesNotMatch(html, /no third-party code|random identifier that Shott makes/);
});

test("the home page states the free price, links the agent pages, and carries the app schema", async () => {
  const html = await page("index.html");
  assert.match(html, /Shott is free: \$0, no subscription, no in-app purchase and no watermark/);
  assert.match(html, /<meta name="stoicrank-verify" content="33572569cb4b97c6d2aadf6c"/);
  assert.match(html, /href="\/pricing\/"/);
  assert.match(html, /href="\/docs\/"/);
  assert.match(html, /href="\/changelog\/"/);
  assert.match(html, /href="\/index\.md"/);
  assert.match(html, /"@type":"SoftwareApplication"/);
  assert.match(html, /"price":"0","priceCurrency":"USD"/);
  assert.doesNotMatch(html, /aggregateRating/);
});

test("pricing, docs and changelog are readable text", async () => {
  const pricing = await page("pricing/index.html");
  assert.match(pricing, /<td[^>]*>\$0<\/td>/);
  assert.match(pricing, /No subscription/);
  const docs = await page("docs/index.html");
  assert.match(docs, /There is no account and no login/);
  assert.match(docs, /Edit in Shott/);
  const changelog = await page("changelog/index.html");
  assert.match(changelog, /0\.1\.39/);
  assert.match(changelog, /keeps the canvas still/);
});

test("llms.txt names the app and links pricing, docs and changelog", async () => {
  const text = await readFile(path.join(dist, "llms.txt"), "utf8");
  assert.match(text, /^# Shott\n/);
  assert.match(text, /https:\/\/shott\.duyet\.net\/pricing\//);
  assert.match(text, /https:\/\/shott\.duyet\.net\/docs\//);
  assert.match(text, /https:\/\/shott\.duyet\.net\/changelog\//);
  assert.ok(text.length < 4000);
});

test("the worker serves markdown for Accept: text/markdown and leaves other paths alone", async () => {
  const worker = await import("../worker.js");
  assert.equal(worker.markdownPath("/"), "/index.md");
  assert.equal(worker.markdownPath("/pricing/"), "/pricing.md");
  const seen = [];
  const files = { "/index.md": "# Shott\n\nFree." };
  const env = {
    ASSETS: {
      fetch: (r) => {
        const pathname = new URL(r.url).pathname;
        seen.push(pathname);
        const body = files[pathname];
        return new Response(body ?? "missing", { status: body ? 200 : 404 });
      },
    },
  };
  const home = await worker.default.fetch(new Request("https://shott.duyet.net/", { headers: { accept: "text/markdown" } }), env);
  assert.equal(home.headers.get("content-type"), "text/markdown; charset=utf-8");
  assert.match(await home.text(), /^# Shott/);
  const html = await worker.default.fetch(new Request("https://shott.duyet.net/pricing/"), env);
  assert.equal(await html.text(), "missing");
  assert.deepEqual(seen, ["/index.md", "/pricing/"]);
});

test("the worker relays /ingest to PostHog and serves every other path from the build", async () => {
  const worker = await import("../worker.js");
  const target = (p) => worker.ingestTarget(new URL("https://shott.duyet.net" + p)).href;
  assert.equal(target("/ingest/e/?ip=0&ver=1"), "https://us.i.posthog.com/e/?ip=0&ver=1");
  assert.equal(target("/ingest/flags/?v=2"), "https://us.i.posthog.com/flags/?v=2");
  assert.equal(target("/ingest/static/array.js"), "https://us-assets.i.posthog.com/static/array.js");
  assert.equal(worker.ingestTarget(new URL("https://shott.duyet.net/ingest//evil.example/")), null);
  assert.equal(worker.ingestTarget(new URL("https://shott.duyet.net/ingest/\\evil.example")), null);
  const seen = [];
  const env = { ASSETS: { fetch: (r) => (seen.push(new URL(r.url).pathname), new Response("asset")) } };
  const real = globalThis.fetch;
  globalThis.fetch = async (u, init) => (seen.push(String(u), init.headers.get("cookie")), new Response("relayed"));
  try {
    assert.equal(await (await worker.default.fetch(new Request("https://shott.duyet.net/privacy/"), env)).text(), "asset");
    const sent = new Request("https://shott.duyet.net/ingest/e/", { method: "POST", body: "{}", headers: { cookie: "a=b" } });
    assert.equal(await (await worker.default.fetch(sent, env)).text(), "relayed");
    const offHost = await worker.default.fetch(new Request("https://shott.duyet.net/ingest//evil.example/"), env);
    assert.equal(offHost.status, 404);
    assert.equal(await offHost.text(), "Not found");
    const backslash = await worker.default.fetch(new Request("https://shott.duyet.net/ingest/\\evil.example"), env);
    assert.equal(backslash.status, 404);
  } finally {
    globalThis.fetch = real;
  }
  assert.deepEqual(seen, ["/privacy/", "https://us.i.posthog.com/e/", null]);
});
