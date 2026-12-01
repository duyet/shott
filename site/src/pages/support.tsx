import { useEffect, useState, type ReactNode } from "react";

import { Accordion, AccordionContent, AccordionItem, AccordionTrigger } from "@/components/ui/accordion";
import { DocPage, ContactLink } from "@/components/layout";
import { TESTFLIGHT_URL } from "@/routes";

const link = "underline underline-offset-4 hover:text-primary";

const faqs: { id: string; q: string; a: ReactNode }[] = [
  { id: "open", q: "How do I open a screenshot?", a: "Tap Edit latest screenshot on the home screen and allow Photos access. You can also tap Paste, Choose from Photos, or Open File." },
  { id: "photos", q: "Shott cannot open my latest screenshot", a: "Open Settings, Shott, Photos and allow access. If you chose Selected Photos, allow access to all photos so Shott can find your newest screenshot. Paste, Choose from Photos, and Open File work without it." },
  { id: "adjust", q: "What can I adjust?", a: "Backdrop, shadow, inset, and the outer and inner corner radius have sliders. The result can be auto, 1:1, 4:5, 9:16, or 16:9." },
  { id: "crop", q: "How does crop work?", a: "Open Crop, then drag the corners or lock an aspect. Pinch to zoom up to 16x. Undo and redo are at the top of the editor." },
  { id: "export", q: "How do I get the result out?", a: "Tap Copy for a full-resolution PNG on the pasteboard. The buttons beside it save to Photos or open the share sheet. Saving asks for add-only access to Photos." },
  { id: "shortcuts", q: "How do I use the share sheet, Shortcuts, or Back Tap?", a: "In any share sheet, choose Edit in Shott to preview an image and copy it. In the Shortcuts app, add the Edit in Shott action and run it with an image. To start it from Back Tap, go to Settings, Accessibility, Touch, Back Tap, and pick your shortcut." },
  { id: "pro", q: "What does Shott Pro unlock?", a: "Mesh gradients, 8 wallpapers, and a default backdrop for new screenshots. It is one purchase with no subscription. Solid colors, linear gradients, crop, copy, save, and share work without it." },
  { id: "restore", q: "How do I restore Pro?", a: "Open Settings in Shott (the gear on the home screen) and tap Restore Purchases. Use the Apple Account you bought with." },
  {
    id: "refund",
    q: "How do I get a refund?",
    a: (
      <>
        Apple handles refunds. In Settings, tap Request a refund. It appears only while Pro is owned. You can also use{" "}
        <a className={link} href="https://reportaproblem.apple.com">reportaproblem.apple.com</a>.
      </>
    ),
  },
  {
    id: "beta",
    q: "How do I send beta feedback?",
    a: (
      <>
        Join the <a className={link} href={TESTFLIGHT_URL}>TestFlight beta</a> and use Share Beta Feedback in TestFlight, or email me.
      </>
    ),
  },
  {
    id: "data",
    q: "What happens to my screenshots?",
    a: (
      <>
        They stay on your iPhone. See the <a className={link} href="/privacy/">privacy policy</a>.
      </>
    ),
  },
];

// Deep links like /support/#pro open the matching answer.
function useHashItem() {
  const [value, setValue] = useState("");
  useEffect(() => {
    const sync = () => {
      const id = decodeURIComponent(location.hash.slice(1));
      if (!faqs.some((f) => f.id === id)) return;
      setValue(id);
      requestAnimationFrame(() => document.getElementById(id)?.scrollIntoView());
    };
    sync();
    addEventListener("hashchange", sync);
    return () => removeEventListener("hashchange", sync);
  }, []);
  return [value, setValue] as const;
}

export function Support() {
  const [value, setValue] = useHashItem();
  return (
    <DocPage
      title="Support"
      intro={
        <>
          Email <ContactLink /> or open an issue on{" "}
          <a className={link} href="https://github.com/duyet/shott/issues">GitHub</a>.
        </>
      }
    >
      <Accordion type="single" collapsible value={value} onValueChange={setValue} className="mt-8 rounded-xl border px-6">
        {faqs.map((f) => (
          <AccordionItem key={f.id} value={f.id} id={f.id}>
            <AccordionTrigger>{f.q}</AccordionTrigger>
            <AccordionContent className="text-muted-foreground">{f.a}</AccordionContent>
          </AccordionItem>
        ))}
      </Accordion>
    </DocPage>
  );
}
