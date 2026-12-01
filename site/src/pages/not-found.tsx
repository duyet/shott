import { DocPage } from "@/components/layout";

export function NotFound() {
  return (
    <DocPage
      title="Page not found"
      intro={
        <>
          That page does not exist. Go to the <a href="/" className="underline underline-offset-4 hover:text-primary">home page</a> or the{" "}
          <a href="/support/" className="underline underline-offset-4 hover:text-primary">support page</a>.
        </>
      }
    />
  );
}
