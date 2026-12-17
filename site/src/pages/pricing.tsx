import { DocPage, DocSection } from "@/components/layout";
import { APP_STORE_URL } from "@/routes";

export function Pricing() {
  return (
    <DocPage
      title="Pricing"
      intro="Shott is free. The download includes every tool and every backdrop. There is no subscription, no in-app purchase and no watermark."
    >
      <DocSection title="Plans">
        <table className="w-full text-left text-sm">
          <thead>
            <tr>
              <th className="py-2 pr-4 font-extrabold">Plan</th>
              <th className="py-2 pr-4 font-extrabold">Price</th>
              <th className="py-2 pr-4 font-extrabold">Billing</th>
              <th className="py-2 font-extrabold">Limits</th>
            </tr>
          </thead>
          <tbody>
            <tr>
              <td className="py-2 pr-4">Shott</td>
              <td className="py-2 pr-4">$0</td>
              <td className="py-2 pr-4">Free. No subscription.</td>
              <td className="py-2">Every backdrop, hide style, arrow, note and export is included. No account.</td>
            </tr>
          </tbody>
        </table>
        <p>
          Download it on the <a href={APP_STORE_URL}>App Store</a>. Apple sets the storefront. The price is $0 in US dollars.
        </p>
      </DocSection>
    </DocPage>
  );
}
