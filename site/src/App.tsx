import { Layout } from "@/components/layout";
import { Changelog } from "@/pages/changelog";
import { Docs } from "@/pages/docs";
import { Home } from "@/pages/home";
import { NotFound } from "@/pages/not-found";
import { Pricing } from "@/pages/pricing";
import { Privacy } from "@/pages/privacy";
import { Support } from "@/pages/support";
import { Terms } from "@/pages/terms";

const pages: Record<string, () => React.JSX.Element> = {
  "/": Home,
  "/pricing/": Pricing,
  "/docs/": Docs,
  "/changelog/": Changelog,
  "/support/": Support,
  "/privacy/": Privacy,
  "/terms/": Terms,
};

export function App({ path }: { path: string }) {
  const Page = pages[path] ?? NotFound;
  return (
    <Layout>
      <Page />
    </Layout>
  );
}
