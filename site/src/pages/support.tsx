import { useEffect, useState, type ReactNode } from "react";

import { Accordion, AccordionContent, AccordionItem, AccordionTrigger } from "@/components/ui/accordion";
import { DocPage, ContactLink } from "@/components/layout";
import { TESTFLIGHT_URL } from "@/routes";

const link = "underline underline-offset-4 hover:text-primary";

const faqs: { id: string; q: string; a: ReactNode }[] = [
  { id: "open", q: "How do I open a screenshot?", a: "Tap Edit latest screenshot on the home screen and allow Photos access. You can also tap Paste, Choose from Photos, or Open File." },
  { id: "photos", q: "Shott cannot open my latest screenshot", a: "Open Settings, Shott, Photos and allow access. If you chose Selected Photos, allow access to all photos so Shott can find your newest screenshot. Paste, Choose from Photos, and Open File work without it." },
  { id: "backdrop", q: "What backdrops are there?", a: "Solid colors, linear and mesh gradients, 8 wallpapers, and your own photos. Sliders set padding, shadow, inset and corner radius, and the result can be auto, 1:1, 4:5, 9:16, or 16:9. Set any backdrop as the default for new screenshots." },
  { id: "redact", q: "How do I hide something?", a: "Drag over it on the image. New boxes blur only the words in them. The bar next to the box switches between Text and Area. Tap the button beside the switch to choose Blur, Pixelate, Redact or Erase, pick a color and set how strong the blur or how coarse the blocks are. Hold a color for more colors. Use Erase or Redact for passwords and codes. New screenshots open with emails, phone and card numbers, codes and keys already hidden; tap the wand to look again, or turn it off in Settings. Drag the box to move it, or a corner to resize it." },
  { id: "text", q: "How do I copy text from a screenshot?", a: "Open Text, then drag over a message, or tap Copy all text. QR codes and links are read too. It all runs on your iPhone." },
  { id: "crop", q: "How does crop work?", a: "Open Crop, then drag the corners or lock an aspect. Pinch to zoom up to 16x. Undo and redo are at the top of the editor." },
  { id: "export", q: "How do I get the result out?", a: "Tap Copy for a full-resolution PNG on the pasteboard. The buttons beside it save to Photos or open the share sheet. Saving asks for add-only access to Photos." },
  { id: "settings", q: "Can Copy also save to Photos?", a: "Yes. Tap the gear on the home screen and turn on Save to Photos on Copy. Keep editing after Copy leaves the editor open, so you can copy the same screenshot again with another look. Reset editor choices clears the default backdrop and the hide style, color and strength Shott remembers." },
  { id: "shortcuts", q: "How do I use the share sheet, Shortcuts, or Back Tap?", a: "Take a screenshot, tap Share, then Edit in Shott. The full editor opens in the share sheet, with backdrops, redaction and text. In the Shortcuts app, add the Edit in Shott action and run it with an image. To start it from Back Tap, go to Settings, Accessibility, Touch, Back Tap, and pick your shortcut." },
  {
    id: "refund",
    q: "How do I get a refund?",
    a: (
      <>
        Apple handles refunds for the app. Use{" "}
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
      <Accordion type="single" collapsible value={value} onValueChange={setValue} className="card-soft mt-4 rounded-[2rem] px-6">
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
