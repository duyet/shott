import { ContactLink, DocPage, DocSection } from "@/components/layout";

export function Privacy() {
  return (
    <DocPage
      title="Privacy policy"
      meta="Last updated 7 December 2026"
      intro="Shott edits screenshots on your iPhone. It never uploads your images. If you agree, it sends anonymous usage counts and crash reports, and you can change that in Settings at any time. This website counts visits with Google Analytics."
    >
      <DocSection title="What Shott can access">
        <ul>
          <li>
            <strong>Photos.</strong> Shott never asks to read your photo library. If you pick an image or open a file, Shott sees only that image. Saving uses add-only access.
          </li>
          <li>
            <strong>Pasteboard.</strong> Shott reads the pasteboard when you tap Paste and writes to it when you tap Copy.
          </li>
          <li>
            <strong>Preferences.</strong> Shott stores your settings, your recent edits and the photos you pick as backdrops in its own folder on your iPhone. Shott never uploads them, and it keeps recent edits and backdrop photos out of iCloud and computer backups. A recent edit keeps the screenshot as it was before you hid anything, so you can change the edit later. Clear recent edits in Settings removes them all, along with the backdrop photos you picked, and deleting the app removes everything.
          </li>
        </ul>
      </DocSection>
      <DocSection title="Anonymous usage and crash reports">
        <p>Shott sends a few anonymous events to PostHog, a product analytics service, so the developer can see how the app is used and whether it crashes. Shott asks first, on the first launch, and sends nothing until you tap Share. Change your answer in Settings with Share anonymous usage. Turning it off stops sending and discards anything waiting to be sent. The share extension, Edit in Shott, follows the same answer.</p>
        <ul>
          <li>
            <strong>Usage events.</strong> The app opened, where an edit started (Photos, Files, Paste, Recent, the share sheet or Shortcuts), which tool you opened, the style and kind of a redaction, the kind of backdrop you picked, and a rough size band for text you copied. For the automatic look for private details: what started it, whether it found any, a rough count and a rough time band. For an export: how (copy, save or share), whether the picture had a backdrop, a rough count of hidden areas and a rough time band since the edit opened. A rough count of the steps the edit took before an export or before it closed. Also when opening an image, an export or a preview fails, and whether an edit ended with an export.
          </li>
          <li>
            <strong>Crash reports.</strong> When the app crashes, Apple's MetricKit hands Shott a report. Shott sends the exception type, signal, termination reason, app version and the name of the top binary in the stack.
          </li>
          <li>
            <strong>With every event.</strong> The app version and build, the iOS version, the device family (iPhone or iPad), and a random identifier that Shott makes on your iPhone. The identifier is not linked to your name, your Apple Account or your device, and Shott replaces it when you turn sharing off.
          </li>
        </ul>
        <p>Shott never sends your images, the text in them, file names, or anything you type. Events travel over HTTPS to PostHog's US servers. Like any web request, they arrive from your network's IP address; Shott asks PostHog not to look up a location from it. Shott does not use this data to track you across other apps or sites.</p>
      </DocSection>
      <DocSection title="This website">
        <p>shott.duyet.net uses PostHog, Google Tag Manager and Google Analytics to count visits, which pages are read, App Store link clicks and video plays. PostHog stores nothing on your device and records no sessions. Google sets analytics cookies and derives a rough location from your IP address. Advertising storage and personalization are off for everyone. In the EEA, the UK and Switzerland the site sets no analytics cookies and sends only cookieless pings. A content blocker or Google's opt-out browser add-on stops it. The app's own analytics are described above.</p>
      </DocSection>
      <DocSection title="What Shott does not do">
        <p>Shott has no account, no advertising, no tracking across apps, and no third-party code. If a photo lives in iCloud, iOS may download it for Shott. Shott sends nothing back.</p>
      </DocSection>
      <DocSection title="Retention and deletion">
        <p>Shott holds no account or personal data on any server. The anonymous events are not linked to you, so they cannot be looked up or deleted by person. Events are kept for at most 12 months, then deleted. Turn sharing off to stop them, and delete the app to remove its preferences and random identifier from your iPhone.</p>
      </DocSection>
      <DocSection title="Children">
        <p>Shott collects only the anonymous usage and crash data above, and nothing that identifies anyone, including children.</p>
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
