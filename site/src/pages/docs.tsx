import { DocPage, DocSection } from "@/components/layout";
import { APP_STORE_URL } from "@/routes";

export function Docs() {
  return (
    <DocPage
      title="Docs"
      intro="Shott is a screenshot editor for iPhone and iPad. These pages are public. There is no account and no login."
    >
      <DocSection title="Setup">
        <p>
          Download Shott on the <a href={APP_STORE_URL}>App Store</a>. Open a screenshot from Photos or Files on Home, or paste one. From another app, tap Share, then Edit in Shott. Shott never asks to read your photo library. Saving to Photos uses add-only access.
        </p>
      </DocSection>
      <DocSection title="Hide, then copy">
        <p>
          A new screenshot hides emails, phone and card numbers, codes and keys on open. Tap a word to hide it, or drag a box and pick blur, pixelate, solid or erase. Add a backdrop, an arrow or a note, then tap Copy. Copy puts a full-resolution PNG on the clipboard. The images stay on your device.
        </p>
        <p>
          Longer answers, including Shortcuts and Back Tap, are on the <a href="/support/">support page</a>.
        </p>
      </DocSection>
    </DocPage>
  );
}
