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

test("the Safari banner carries the app id on every page", async () => {
  for (const file of ["index.html", "support/index.html", "privacy/index.html", "404.html"]) {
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
  for (const file of ["index.html", "support/index.html", "privacy/index.html", "terms/index.html", "404.html"]) {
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
  for (const file of ["index.html", "support/index.html", "privacy/index.html", "terms/index.html", "404.html"]) {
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

test("the worker relays /ingest to PostHog and serves every other path from the build", async () => {
  const worker = await import("../worker.js");
  const target = (p) => worker.ingestTarget(new URL("https://shott.duyet.net" + p)).href;
  assert.equal(target("/ingest/e/?ip=0&ver=1"), "https://us.i.posthog.com/e/?ip=0&ver=1");
  assert.equal(target("/ingest/flags/?v=2"), "https://us.i.posthog.com/flags/?v=2");
  assert.equal(target("/ingest/static/array.js"), "https://us-assets.i.posthog.com/static/array.js");
  const seen = [];
  const env = { ASSETS: { fetch: (r) => (seen.push(new URL(r.url).pathname), new Response("asset")) } };
  const real = globalThis.fetch;
  globalThis.fetch = async (u, init) => (seen.push(String(u), init.headers.get("cookie")), new Response("relayed"));
  try {
    assert.equal(await (await worker.default.fetch(new Request("https://shott.duyet.net/privacy/"), env)).text(), "asset");
    const sent = new Request("https://shott.duyet.net/ingest/e/", { method: "POST", body: "{}", headers: { cookie: "a=b" } });
    assert.equal(await (await worker.default.fetch(sent, env)).text(), "relayed");
  } finally {
    globalThis.fetch = real;
  }
  assert.deepEqual(seen, ["/privacy/", "https://us.i.posthog.com/e/", null]);
});
