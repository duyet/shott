import { ArrowRightIcon } from "lucide-react";

import { Doodle, type DoodleName } from "@/components/doodles";
import { Headline } from "@/components/layout";
import { TESTFLIGHT_URL } from "@/routes";

const phones = [
  { src: "/screens/home.jpg", alt: "Shott Home with tiles for Photos and Files" },
  { src: "/screens/editor.jpg", alt: "A screenshot on a pink and yellow gradient in the Shott editor" },
  { src: "/screens/backdrop.jpg", alt: "The Backdrop panel with gradients and wallpapers" },
];

type Feature = { light: string; bold: string; text: string; ground: string; doodle: DoodleName; more?: string; shot?: { src: string; alt: string } };

const features: Feature[] = [
  {
    light: "Open a ", bold: "screenshot", doodle: "camera", more: "open", ground: "bg-sky",
    text: "Pick one from Photos, open a file, or paste an image.",
  },
  {
    light: "Pick a ", bold: "backdrop", doodle: "palette", more: "backdrop", ground: "bg-mustard",
    text: "Colors, linear and mesh gradients, wallpapers, or your own photo. Shott remembers your photos and your default look.",
  },
  {
    light: "Drag to ", bold: "hide", doodle: "redact", more: "redact", ground: "bg-mint",
    text: "Emails, phone and card numbers, codes and keys are hidden the moment a screenshot opens. Drag over anything else: blur just the words, pixelate, black it out or erase it, in the color you pick.",
    shot: { src: "/screens/redact.jpg", alt: "A screenshot in Shott with an email address and a card number hidden under blur and black boxes" },
  },
  {
    light: "Point with an ", bold: "arrow", doodle: "shot", more: "arrow", ground: "bg-lavender",
    text: "Drag to draw an arrow at what matters. Bend it, and pick from four styles, any color and any width.",
  },
  {
    light: "Copy ", bold: "text", doodle: "clipboard", more: "text", ground: "bg-blush",
    text: "Hold a word in a screenshot to copy the text around it. QR codes and links are read too, all on your iPhone.",
    shot: { src: "/screens/text.jpg", alt: "Shott showing the text found in a screenshot, ready to copy" },
  },
  {
    light: "From the ", bold: "share sheet", doodle: "share", more: "shortcuts", ground: "bg-lavender",
    text: "Take a screenshot, tap Share, then Edit in Shott. The full editor opens right there, with backdrops and redaction.",
  },
  {
    light: "Private by ", bold: "design", doodle: "shield", more: "data", ground: "bg-sage",
    text: "Images never leave your iPhone. Shott only counts anonymous usage and crashes if you say yes, and one switch in Settings turns that off.",
  },
  {
    light: "Everything ", bold: "included", doodle: "sparkle", ground: "bg-coral-card",
    text: "Every backdrop and tool is yours. One paid download, no in-app purchase, no watermark.",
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

function Phone({ src, alt, className = "" }: { src: string; alt: string; className?: string }) {
  return (
    <div className={`rounded-[1.6rem] bg-[#141416] p-[4px] shadow-xl shadow-black/20 sm:rounded-[2.2rem] sm:p-[6px] ${className}`}>
      <img src={src} width="640" height="1391" alt={alt} className="block h-auto w-full rounded-[1.3rem] sm:rounded-[1.9rem]" />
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
            <Headline light="Make your screenshot " bold="beautiful" />
          </h1>
          <p className="mt-5 max-w-xl text-lg text-muted-foreground sm:text-xl">
            The iPhone screenshot editor that hides what is private. Shott blurs emails, phone and card numbers the moment a screenshot opens, then you add a backdrop and copy. All on your iPhone.
          </p>
          <div className="mt-8 flex flex-wrap gap-3">
            <a
              href={TESTFLIGHT_URL}
              className="inline-flex h-12 items-center rounded-full bg-primary px-6 font-bold text-primary-foreground shadow-lg shadow-black/15 transition-transform active:scale-95"
            >
              Try the beta
            </a>
            <a
              href="#features"
              className="card-soft inline-flex h-12 items-center rounded-full px-6 font-semibold transition-transform active:scale-95"
            >
              See features
            </a>
          </div>
        </div>

        <div className="relative overflow-hidden rounded-[2rem] bg-lavender px-4 pt-10 sm:px-10 sm:pt-14">
          <Float name="sparkle" className="top-4 left-4 size-12 [--r:-10deg] sm:size-16" />
          <Float name="palette" className="top-6 right-4 size-12 [--r:8deg] sm:size-16" />
          <div className="relative mx-auto grid max-w-md grid-cols-3 items-start gap-3 sm:gap-5">
            <Phone {...phones[0]} className="mt-6 sm:mt-8" />
            <Phone {...phones[1]} />
            <Phone {...phones[2]} className="mt-6 sm:mt-8" />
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

      <section id="features" className="mx-auto max-w-6xl px-4 pt-16 sm:px-6 sm:pt-24">
        <h2 className="text-4xl tracking-tight sm:text-5xl">
          <Headline light="What Shott " bold="does" />
        </h2>
        <p className="mt-3 max-w-xl text-lg text-muted-foreground">Open, beautify or hide, then copy. Five taps or fewer.</p>
        <div className="mt-8 grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
          {features.map((f) => (
            <article key={f.bold} className={`flex flex-col gap-3 rounded-[2rem] p-7 ${f.ground} ${f.more ? "" : "sm:col-span-2 lg:col-span-3"}`}>
              <Doodle name={f.doodle} className="size-24 text-foreground" />
              <h3 className="mt-2 text-2xl tracking-tight">
                <Headline light={f.light} bold={f.bold} />
              </h3>
              <p className="text-base opacity-85">{f.text}</p>
              {f.shot ? <Phone {...f.shot} className="mx-auto mt-2 w-full max-w-[220px]" /> : null}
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
