import { DocPage, DocSection } from "@/components/layout";

const releases = [
  { version: "0.1.39", date: "17 December 2026", note: "Dragging a screenshot keeps the canvas still until you let go, so the picture no longer lags behind your finger." },
  { version: "0.1.38", date: "16 December 2026", note: "The App Store QR code on this website opens the Shott listing." },
  { version: "0.1.37", date: "16 December 2026", note: "Copy, Share and Save sit in one capsule. Moving a picture keeps the backdrop padding equal." },
  { version: "0.1.36", date: "15 December 2026", note: "One Tools button, and the dock makes room for the picture." },
];

export function Changelog() {
  return (
    <DocPage title="Changelog" intro="Recent releases of Shott for iPhone and iPad. Older notes stay on GitHub.">
      <DocSection title="Releases">
        <ul>
          {releases.map((release) => (
            <li key={release.version}>
              <strong>{release.version}</strong> ({release.date}). {release.note}
            </li>
          ))}
        </ul>
        <p>
          The full list is the <a href="https://github.com/duyet/shott/blob/main/CHANGELOG.md">changelog on GitHub</a>.
        </p>
      </DocSection>
    </DocPage>
  );
}
