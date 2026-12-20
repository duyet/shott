import { useEffect, useState, type ReactNode } from "react";

import { Accordion, AccordionContent, AccordionItem, AccordionTrigger } from "@/components/ui/accordion";
import { DocPage, ContactLink } from "@/components/layout";
import { APP_STORE_URL } from "@/routes";

const link = "underline underline-offset-4 hover:text-primary";

const faqs: { id: string; q: string; a: ReactNode }[] = [
  { id: "open", q: "How do I open a screenshot?", a: "Tap Photos or Files on the home screen and pick one. They sit at the bottom of the screen, under your recent edits. If you have copied an image from another app, a Paste card shows under them. None of these needs a permission." },
  { id: "several", q: "Can I put several screenshots on one backdrop?", a: "Yes. Open one screenshot, then tap Add on the dock to add up to five more, picked in the order you want. A strip under the picture shows each one: tap one to edit it, hold one to replace, duplicate or delete it, and drag it to change the order. The layout button at the start of the strip, and More in Backdrop, set a row, a column, a grid or a cascade, the gap, how they line up and whether they share one size. With Backdrop open, drag one screenshot to move it by itself, and Reset positions puts them all back. Copy exports them as one PNG. The share sheet edits one screenshot at a time." },
  { id: "backdrop", q: "What backdrops are there?", a: "Solid colors, linear and mesh gradients, 12 wallpapers, and your own photos, up to 6 picked at once and the last 12 remembered, which you can delete by holding one. Tap a gradient under the picture for a quick one, or open Backdrop for all of them. Behind its More, sliders set padding outside and inset inside, shadow and corner radius, and the result can be auto, 1:1, 4:5, 9:16, or 16:9. New screenshots open with the last backdrop you picked, or with none after you tap Remove." },
  { id: "redact", q: "How do I hide something?", a: "Tap a word on the image and it is hidden at once. For anything else, drag over it. New boxes blur only the words in them. The options for the box show under the picture: Text or Area, and the four styles, Blur, Pixelate, Redact and Erase, as small buttons. Pick one, then a color, and set how strong the blur or how coarse the blocks are (the blur's strength is behind More). Tap the rainbow dot at the end of the colors, or hold a color, for more colors. Use Erase or Redact for passwords and codes. New screenshots open with emails, phone and card numbers, codes and keys already hidden; tap Find private in Hide to look again, or turn it off in Settings. Drag the box to move it, or a corner to resize it." },
  { id: "arrow", q: "How do I point at something with an arrow?", a: "Tap Arrow, then drag on the image from where the arrow starts to what it points at. Pick one of four styles (bold, outline, line or two heads), a color, an edge color and a width. Tap the rainbow dot at the end of the colors, or hold a color, for more colors. The edge row starts with Auto, a white or black edge that suits the color. The edge color and the width are behind More. Drag its ends to aim it, its middle to bend it, or the arrow itself to move it. Tap an arrow any time to change or delete it." },
  { id: "draw", q: "How do I draw on a screenshot?", a: "Tap Draw. Pick the Pen or the Marker, then draw with one finger. Two fingers move and zoom the picture. Each line is one step for Undo. The marker is see-through, so the words under it stay readable. Pick a color and a width. Tap the rainbow dot at the end of the colors, or hold a color, for more colors. The Eraser takes away a line or an arrow you drag across. With a backdrop, lines, arrows and notes can go on the backdrop around the screenshot too, and they move with it. Tap Draw again to put it away, then tap a line to move it, change its color or width, or delete it." },
  { id: "note", q: "How do I add text to a screenshot?", a: "Tap Text and a note appears on the picture, in the look you used last, with the keyboard up: the placeholder is selected, so typing replaces it, and the picture keeps the note above the keyboard. The words are typed right on the picture. Tap the keyboard button to put the keyboard away, and tap the image to add another note. Pick one of four looks (label, plain, outline or highlight), one of five fonts, left, center or right, a color and a size (the fonts and the size are behind More). Tap the rainbow dot at the end of the colors, or hold a color, for more colors. Drag the note to move it, onto the backdrop too, or its corner to size and turn it, as big as the picture with its backdrop or as small as a caption. The size slider is for quick sizes and sits at its top for a bigger note. Tap a note to pick it, tap it again to edit it, and use Delete to remove it. Clear all the words and the note is removed." },
  { id: "text", q: "How do I copy text from a screenshot?", a: "Hold a finger on a word in the image, then tap Copy words in the small menu that opens. Shott copies the words around it and shows what it copied. A QR code is read only when the hold is on words next to it, or before the screenshot's words have been read. Links in what was copied are read too. It all runs on your iPhone." },
  { id: "crop", q: "How does crop work?", a: "Open Crop, then drag the corners or lock an aspect. Pinch to zoom in until you can count the pixels. Undo and redo are under the picture, and a tap with two fingers on the picture undoes too." },
  { id: "export", q: "How do I get the result out?", a: "Tap Copy for a full-resolution PNG on the pasteboard. Copy is the ink capsule in the top bar. On a phone on its side it is the top of the trailing column. Its chevron holds Share and Save to Photos. Saving asks for add-only access to Photos." },
  { id: "settings", q: "Can Copy also save to Photos?", a: "Yes. Tap the gear on the home screen and turn on Save to Photos on Copy. Keep editing after Copy leaves the editor open, so you can copy the same screenshot again with another look. Reset editor choices clears the remembered backdrop, the hide style, color and strength, and the text look, font, color and size Shott remembers." },
  { id: "shortcuts", q: "How do I use the share sheet, Shortcuts, or Back Tap?", a: "Take a screenshot, tap Share, then Edit in Shott. The full editor opens in the share sheet, with backdrops and hiding. In the Shortcuts app, add the Edit in Shott action and run it with an image. To start it from Back Tap, go to Settings, Accessibility, Touch, Back Tap, and pick your shortcut." },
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
    id: "feedback",
    q: "How do I send feedback?",
    a: (
      <>
        Email me, or leave a rating and review on the <a className={link} href={APP_STORE_URL}>App Store</a>.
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
