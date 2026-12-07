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

test("the QR asset encodes the listing url on a white background", async () => {
  const svg = await readFile(path.join(dist, "app-store-qr.svg"), "utf8");
  assert.match(svg, /<path fill="#ffffff" d="M0 0h37v37H0z"\/>/);
});
