import { ContactLink, DocPage, DocSection } from "@/components/layout";

export function Terms() {
  return (
    <DocPage
      title="Terms of use"
      meta="Last updated 1 December 2026"
      intro="Apple's Standard End User License Agreement covers Shott. These short terms add to it."
    >
      <DocSection title="Licence">
        <p>
          You get a licence to use Shott under <a href="https://www.apple.com/legal/internet-services/itunes/dev/stdeula/">Apple's Standard EULA</a>. If these terms and the EULA disagree, the EULA applies.
        </p>
      </DocSection>
      <DocSection title="Your screenshots">
        <p>Your images stay yours. Shott processes them on your iPhone and does not upload them. You are responsible for having the right to edit and share them.</p>
      </DocSection>
      <DocSection title="Price">
        <p>Every feature of Shott is included in the app. There is no subscription and no in-app purchase. Apple takes any payment for the app.</p>
      </DocSection>
      <DocSection title="Refunds">
        <p>
          Apple decides refunds. Go to <a href="https://reportaproblem.apple.com">reportaproblem.apple.com</a>. If you live in the EU or the UK, you can withdraw from a digital purchase within 14 days, as Apple's terms describe.
        </p>
      </DocSection>
      <DocSection title="No warranty">
        <p>Shott is provided as is, without warranty. The law may limit this clause, and nothing here removes rights you have as a consumer. To the extent the law allows, I am not liable for loss that comes from using Shott.</p>
      </DocSection>
      <DocSection title="Changes">
        <p>Changed terms are posted at this address with a new date.</p>
      </DocSection>
      <DocSection title="Contact">
        <p>
          Email <ContactLink />.
        </p>
      </DocSection>
    </DocPage>
  );
}
