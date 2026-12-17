// Renders every route to real static HTML in dist/ using the SSR bundle.
import { mkdir, readFile, rm, writeFile } from "node:fs/promises";
import path from "node:path";
import { pathToFileURL } from "node:url";

const root = path.resolve(import.meta.dirname, "..");
const dist = path.join(root, "dist");
const ssr = path.join(root, ".ssr");

const { render, routes, notFound, SITE_URL } = await import(pathToFileURL(path.join(ssr, "entry-server.js")).href);
const template = await readFile(path.join(dist, "index.html"), "utf8");

const esc = (s) => s.replace(/&/g, "&amp;").replace(/"/g, "&quot;").replace(/</g, "&lt;");

// Price matches /pricing/: free, $0, no rating (none is shown on the page).
const softwareSchema = JSON.stringify({
  "@context": "https://schema.org",
  "@type": "SoftwareApplication",
  name: "Shott",
  applicationCategory: "GraphicsApplication",
  operatingSystem: "iOS, iPadOS",
  offers: { "@type": "Offer", price: "0", priceCurrency: "USD" },
  url: SITE_URL,
});

for (const route of [...routes, notFound]) {
  const url = SITE_URL + route.path;
  const head = [
    `<title>${esc(route.title)}</title>`,
    `<meta name="description" content="${esc(route.description)}" />`,
    route === notFound ? "" : `<link rel="canonical" href="${url}" />\n    <meta property="og:url" content="${url}" />`,
    `<meta property="og:title" content="${esc(route.title)}" />`,
    `<meta property="og:description" content="${esc(route.description)}" />`,
    `<meta name="twitter:title" content="${esc(route.title)}" />`,
    `<meta name="twitter:description" content="${esc(route.description)}" />`,
    route.path === "/" ? `<script type="application/ld+json">${softwareSchema}</script>` : "",
  ].filter(Boolean).join("\n    ");
  const html = template.replace("<!--head-html-->", () => head).replace("<!--app-html-->", () => render(route.path));
  const out = path.join(dist, route.file);
  await mkdir(path.dirname(out), { recursive: true });
  await writeFile(out, html);
  console.log("prerendered", route.file);
}

// The sitemap lists every real route, so it cannot drift from routes.ts. robots.txt points at it.
const urls = routes.map((route) => `  <url><loc>${SITE_URL}${route.path}</loc></url>`).join("\n");
await writeFile(
  path.join(dist, "sitemap.xml"),
  `<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n${urls}\n</urlset>\n`,
);
console.log("wrote sitemap.xml");

await rm(ssr, { recursive: true, force: true });
