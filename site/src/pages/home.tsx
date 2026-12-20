import { ArrowRightIcon } from "lucide-react";

import { Doodle, type DoodleName } from "@/components/doodles";
import { Headline } from "@/components/layout";
import screens from "@/screens.json";
import { APP_STORE_URL } from "@/routes";

// Each demo is a crop of a UI test capture (scripts/appstore_screens.py). screens.json holds its size and whether it also has a GIF.
const hero = [
  { name: "hidden", alt: "A screenshot opened in Shott with an email address already blurred" },
  { name: "editor", alt: "A screenshot on a pink and yellow gradient in the Shott editor, with the Copy button" },
  { name: "backdrop", alt: "Backdrop choices under a screenshot on a blue gradient" },
] as const;

type Shot = { name: keyof typeof screens; alt: string };
type Feature = { light: string; bold: string; text: string; ground: string; doodle: DoodleName; more?: string; shots?: Shot[] };

// Every shot is a /screens capture that CI regenerates from the UI tests (scripts/appstore_screens.py).
const features: Feature[] = [
  {
    light: "Open a ", bold: "screenshot", doodle: "camera", more: "open", ground: "bg-sky",
    text: "Got a screenshot? Toss it in. Pick from Photos, open a file, or paste. All three sit at the bottom, right under your thumb.",
    shots: [{ name: "home", alt: "Shott Home with recent edits above the Photos and Files tiles" }],
  },
  {
    light: "Pick a ", bold: "backdrop", doodle: "palette", more: "backdrop", ground: "bg-mustard",
    text: "Colors, linear and mesh gradients, wallpapers, or a photo of your cat, with a blur slider. Shott remembers your photos and your last look, so the next screenshot opens already dressed.",
    shots: [
      { name: "backdrop", alt: "Backdrop choices under a screenshot on a blue gradient" },
    ],
  },
  {
    light: "Hidden ", bold: "on open", doodle: "shield", more: "redact", ground: "bg-blush",
    text: "Your email? Already hidden. Emails, phone and card numbers, codes and keys hide the moment a screenshot opens. Changed your mind? Undo takes it back, and Find private in Hide looks again.",
    shots: [{ name: "hidden", alt: "A screenshot opened in Shott with an email address already blurred and a toast saying it hid 1 private detail" }],
  },
  {
    light: "Tap to ", bold: "hide", doodle: "redact", more: "redact", ground: "bg-mint",
    text: "Tap a word and poof, it is hidden. Drag a box over anything else. Blur just the words, pixelate, black it out or erase it, in the color you pick.",
    shots: [{ name: "redact", alt: "A redaction box on a screenshot, with Text and Area, four styles and colors under the picture" }],
  },
  {
    light: "Several on ", bold: "one backdrop", doodle: "plantFrame", more: "several", ground: "bg-lavender",
    text: "Open one screenshot, then add up to five more. A row, a column, a grid or a cascade, your call. They share one backdrop and copy as one picture.",
    shots: [{ name: "multi", alt: "Three screenshots in a grid on one gradient backdrop" }],
  },
  {
    light: "Draw ", bold: "on it", doodle: "check", more: "draw", ground: "bg-sky",
    text: "Draw and highlight like it is paper. The marker is see-through, so the words under it stay readable, and the eraser is there for regrets.",
    shots: [{ name: "draw", alt: "A screenshot with a highlighted line, an underline and a check mark, above the pen, the marker and the eraser" }],
  },
  {
    light: "Point with an ", bold: "arrow", doodle: "shot", more: "arrow", ground: "bg-lavender",
    text: "Tap Arrow and drag at the good part. Bend it, then pick one of four styles, a color and a width.",
    shots: [{ name: "arrow", alt: "Two arrows on a screenshot, one bent, with the arrow styles and colors under the picture" }],
  },
  {
    light: "Add ", bold: "text", doodle: "sparkle", more: "note", ground: "bg-sky",
    text: "Tap Text and type, right on the picture. Pick a label, plain words, an outline or a highlight, then one of five fonts and a color. Drag the corner to size and turn it, as big as the picture.",
    shots: [{ name: "label", alt: "A note reading Look here on a screenshot, with four looks and colors under the picture" }],
  },
  {
    light: "Crop and ", bold: "turn", doodle: "sparkle", more: "crop", ground: "bg-sage",
    text: "Drag the corners or lock an aspect, then turn the screenshot a quarter. Pinch to zoom in until you can count the pixels.",
    shots: [{ name: "crop", alt: "Corner handles on a screenshot, with aspect choices under it" }],
  },
  {
    light: "Copy ", bold: "text", doodle: "clipboard", more: "text", ground: "bg-blush",
    text: "Hold a word in a screenshot and tap Copy words to grab the text around it. A QR code is read only when that hold is on words next to it, or before the screenshot's words have been read. Links are read too, all on your device.",
    shots: [{ name: "text", alt: "Shott after a hold on a message, with a toast saying Copied 2 lines" }],
  },
  {
    light: "Copy in ", bold: "one tap", doodle: "check", ground: "bg-coral-card", more: "export",
    text: "One tap. Copied. Copy sits in the top bar, puts a full-resolution PNG on the clipboard, keeps the edit in Recent and takes you home.",
    shots: [{ name: "editor", alt: "A finished screenshot on a gradient backdrop with the Copy button in the top bar" }],
  },
  {
    light: "Back to your ", bold: "recent edits", doodle: "plantFrame", more: "open", ground: "bg-sky",
    text: "Every edit stays in Recent on Home. In the editor, the Recent chip in the tray swaps to another edit without leaving.",
    shots: [
      { name: "recent", alt: "Shott Home with a grid of recent edits" },
      { name: "stack", alt: "Recent edits listed under the picture in the editor, in dark mode" },
    ],
  },
  {
    light: "Light or ", bold: "dark", doodle: "sparkle", ground: "bg-lavender",
    text: "Shott follows your system. Dark mode is a warm cocoa, and it looks good after dark.",
    shots: [{ name: "dark", alt: "The Shott editor in dark mode" }],
  },
  {
    light: "From the ", bold: "share sheet", doodle: "share", more: "shortcuts", ground: "bg-mustard",
    text: "Take a screenshot, tap Share, then Edit in Shott. The whole editor opens right there, backdrops and hiding included.",
    shots: [{ name: "share", alt: "The iOS share sheet with Edit in Shott in the list of actions" }],
  },
  {
    light: "Private by ", bold: "design", doodle: "shield", more: "data", ground: "bg-sage",
    text: "Your images never leave your device. Shott only counts anonymous usage and crashes if you say yes, and one switch in Settings turns that off.",
  },
  {
    light: "Everything ", bold: "included", doodle: "sparkle", ground: "bg-coral-card",
    text: "Every backdrop and tool is yours from the first launch. Shott is free: $0, no subscription, no in-app purchase and no watermark.",
  },
];

const loop: { doodle: DoodleName; light: string; bold: string }[] = [
  { doodle: "shot", light: "Open ", bold: "a screenshot" },
  { doodle: "redact", light: "Beautify or ", bold: "hide" },
  { doodle: "clipboard", light: "Then ", bold: "copy" },
];

function More({ id }: { id: string }) {
  return (
    <a href={`/support/#${id}`} className="inline-flex items-center gap-1 text-sm font-bold underline-offset-4 hover:underline">
      Learn more <ArrowRightIcon className="size-4" />
    </a>
  );
}

function Demo({ name, alt, animate = true, className = "" }: { name: keyof typeof screens; alt: string; animate?: boolean; className?: string }) {
  const { w, h } = screens[name];
  const still = `/screens/${name}.jpg`;
  const frame = `overflow-hidden rounded-[1.4rem] bg-card shadow-xl shadow-black/15 ${className}`;
  const img = (src: string) => (
    <img src={src} width={w} height={h} alt={alt} loading={animate ? "lazy" : undefined} decoding="async" className="block h-auto w-full" />
  );
  return (
    <div className={frame}>
      {animate && screens[name].gif ? (
        <picture>
          <source media="(prefers-reduced-motion: reduce)" srcSet={still} />
          {img(`/screens/${name}.gif`)}
        </picture>
      ) : (
        img(still)
      )}
    </div>
  );
}

function Float({ name, className }: { name: DoodleName; className: string }) {
  return <Doodle name={name} className={`bob pointer-events-none absolute text-foreground ${className}`} />;
}

export function Home() {
  return (
    <main>
      <section id="overview" className="mx-auto grid max-w-6xl gap-10 px-4 pt-10 sm:px-6 sm:pt-16 lg:grid-cols-[1fr_1.1fr] lg:items-center">
        <div>
          <p className="inline-flex items-center gap-2 rounded-full bg-card px-3 py-1 text-sm font-semibold shadow-card">
            <span className="size-2 rounded-full bg-coral" /> An iPhone and iPad app
          </p>
          <h1 className="mt-5 text-5xl tracking-tight text-balance sm:text-7xl">
            <Headline light="Screenshots that " bold="keep secrets" />
          </h1>
          <p className="mt-5 max-w-xl text-lg text-muted-foreground sm:text-xl">
            The screenshot editor for iPhone and iPad that hides your email before you hit send. Shott blurs emails, phone and card numbers the moment a screenshot opens. Add a backdrop, tap Copy, done. Your images stay on your device.
          </p>
          <div className="mt-8 flex flex-wrap items-center gap-3">
            <a href={APP_STORE_URL} className="inline-flex transition-transform active:scale-95">
              <img src="/badges/download-on-the-app-store.svg" width={168} height={56} alt="Download Shott on the App Store" className="h-14 w-auto" />
            </a>
            <a
              href="#features"
              className="card-soft inline-flex h-12 items-center rounded-full px-6 font-semibold transition-transform active:scale-95"
            >
              See features
            </a>
          </div>
          <div className="mt-6 flex items-center gap-4 max-sm:hidden [@media(hover:none)]:hidden">
            <img src="/app-store-qr.svg" width={96} height={96} alt="QR code that opens Shott on the App Store" className="size-24 rounded-xl" />
            <p className="text-sm text-muted-foreground">Scan with your iPhone camera</p>
          </div>
        </div>

        <div className="relative overflow-hidden rounded-[2rem] bg-lavender px-4 pt-10 sm:px-10 sm:pt-14">
          <Float name="sparkle" className="top-4 left-4 size-12 [--r:-10deg] sm:size-16" />
          <Float name="palette" className="top-6 right-4 size-12 [--r:8deg] sm:size-16" />
          <div className="relative mx-auto grid max-w-md grid-cols-3 items-start gap-3 sm:gap-5">
            <Demo {...hero[0]} animate={false} className="mt-6 sm:mt-8" />
            <Demo {...hero[1]} animate={false} />
            <Demo {...hero[2]} animate={false} className="mt-6 sm:mt-8" />
          </div>
        </div>
      </section>

      <section aria-label="The loop" className="mx-auto max-w-6xl px-4 pt-6 sm:px-6">
        <ol className="card-soft flex flex-col items-stretch gap-2 rounded-[2rem] p-4 sm:flex-row sm:items-center sm:gap-3 sm:p-5">
          {loop.map((step, i) => (
            <li key={step.bold} className="contents">
              <div className="flex flex-1 items-center gap-4 rounded-[1.5rem] bg-muted px-4 py-3">
                <Doodle name={step.doodle} className="size-12 shrink-0 text-foreground" />
                <span className="text-lg tracking-tight">
                  <Headline light={step.light} bold={step.bold} />
                </span>
              </div>
              {i < loop.length - 1 ? (
                <ArrowRightIcon aria-hidden="true" className="mx-auto size-6 shrink-0 rotate-90 text-coral sm:rotate-0" strokeWidth={3} />
              ) : null}
            </li>
          ))}
        </ol>
      </section>

<section id="film" aria-label="Launch film" className="mx-auto max-w-6xl px-4 pt-16 sm:px-6 sm:pt-24">
        <h2 className="text-4xl tracking-tight sm:text-5xl">
          <Headline light="See it in " bold="action" />
        </h2>
        <p className="mt-3 max-w-xl text-lg text-muted-foreground">Before you hit send: hide what is private, add a backdrop, copy.</p>
        <div className="mt-8 overflow-hidden rounded-[2rem] shadow-xl shadow-black/15 max-sm:hidden">
          <video controls playsInline preload="none" poster="/film/poster-16x9.jpg" className="block aspect-video w-full">
            <source src="/film/shott-launch-16x9.mp4" type="video/mp4" />
            <track kind="captions" src="/film/shott-launch-16x9.vtt" srcLang="en" label="English" default />
          </video>
        </div>
        {/* Phones get the vertical cut, with captions burned in for muted autoplay feeds. */}
        <div className="mx-auto mt-8 w-full max-w-sm overflow-hidden rounded-[2rem] shadow-xl shadow-black/15 sm:hidden">
          <video controls playsInline preload="none" poster="/film/poster-9x16.jpg" className="block aspect-[9/16] w-full">
            <source src="/film/shott-launch-9x16.mp4" type="video/mp4" />
          </video>
        </div>
      </section>

      <section id="features" className="mx-auto max-w-6xl px-4 pt-16 sm:px-6 sm:pt-24">
        <h2 className="text-4xl tracking-tight sm:text-5xl">
          <Headline light="What Shott " bold="does" />
        </h2>
        <p className="mt-3 max-w-xl text-lg text-muted-foreground">Open, beautify or hide, then copy. Five taps or fewer.</p>
        <div className="mt-8 grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
          {features.map((f) => (
            <article key={f.bold} className={`flex flex-col gap-3 rounded-[2rem] p-7 ${f.ground} ${f.shots ? "" : "sm:col-span-2 lg:col-span-3"}`}>
              <Doodle name={f.doodle} className="size-24 text-foreground" />
              <h3 className="mt-2 text-2xl tracking-tight">
                <Headline light={f.light} bold={f.bold} />
              </h3>
              <p className="text-base opacity-85">{f.text}</p>
              {f.shots ? (
                <div className="mt-2 flex flex-col gap-3">
                  {f.shots.map((s) => (
                    <Demo key={s.name} {...s} />
                  ))}
                </div>
              ) : null}
              {f.more ? (
                <div className="mt-auto pt-2">
                  <More id={f.more} />
                </div>
              ) : null}
            </article>
          ))}
        </div>
      </section>
    </main>
  );
}
