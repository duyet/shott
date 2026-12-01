import { ContactLink, DocPage, DocSection } from "@/components/layout";

export function Privacy() {
  return (
    <DocPage
      title="Privacy policy"
      meta="Last updated 1 December 2026"
      intro="Shott edits screenshots on your iPhone. It does not collect your data, send it to a server, or share it with anyone."
    >
      <DocSection title="What Shott can access">
        <ul>
          <li>
            <strong>Photos.</strong> Shott reads your photo library only when you tap Edit latest screenshot, to find your newest screenshot. Saving uses add-only access. If you pick an image or open a file, Shott sees only that image.
          </li>
          <li>
            <strong>Pasteboard.</strong> Shott reads the pasteboard when you tap Paste and writes to it when you tap Copy.
          </li>
          <li>
            <strong>Preferences.</strong> Shott stores your default backdrop and the date of the last screenshot you opened in the app's own settings on your iPhone.
          </li>
        </ul>
      </DocSection>
      <DocSection title="What Shott does not do">
        <p>Shott has no account, no analytics, no advertising, no tracking, and no third-party code. It makes no network requests of its own. If a photo lives in iCloud, iOS may download it for Shott. Shott sends nothing back.</p>
      </DocSection>
      <DocSection title="Purchases">
        <p>Apple processes in-app purchases. Shott does not receive your payment details, your name, or your Apple Account. Apple handles refunds.</p>
      </DocSection>
      <DocSection title="Retention and deletion">
        <p>Shott holds no data about you on any server, so there is nothing to delete. Deleting the app removes its preferences from your iPhone.</p>
      </DocSection>
      <DocSection title="Children">
        <p>Shott collects no data from anyone, including children.</p>
      </DocSection>
      <DocSection title="Changes">
        <p>A changed policy is posted at this address with a new date.</p>
      </DocSection>
      <DocSection title="Contact">
        <p>
          Email <ContactLink />.
        </p>
      </DocSection>
    </DocPage>
  );
}
