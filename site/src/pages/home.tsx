import { ArrowRightIcon } from "lucide-react";

import { TESTFLIGHT_URL } from "@/routes";

const phones = [
  { src: "/screens/home.jpg", alt: "Shott Home with four pastel tiles: Latest screenshot, Photos, Files and Paste" },
  { src: "/screens/editor.jpg", alt: "A screenshot on a pink and yellow gradient in the Shott editor" },
  { src: "/screens/redact.jpg", alt: "A box drawn over a message, with a bar to blur, pixelate or erase it" },
];

type Feature = { title: [string, string]; text: string; more: string; src: string; pos: string; alt: string; ground: string };

const features: Feature[] = [
  {
    title: ["Open your ", "latest"],
    text: "One tap opens your newest screenshot. Or paste an image, pick one from Photos, or open a file.",
    more: "open", src: "/screens/home.jpg", pos: "50% 12%", alt: "The Shott Home screen", ground: "bg-sky",
  },
  {
    title: ["Pick a ", "backdrop"],
    text: "Colors, linear and mesh gradients, wallpapers, or your own photo. Shott remembers your photos and your default look.",
    more: "backdrop", src: "/screens/backdrop.jpg", pos: "50% 70%", alt: "The Backdrop panel", ground: "bg-mustard",
  },
  {
    title: ["Drag to ", "hide"],
    text: "Drag over anything private. Shott blurs just the words, or the whole area. Switch to pixelate or erase next to the box.",
    more: "redact", src: "/screens/redact.jpg", pos: "50% 30%", alt: "A redaction box with its bar", ground: "bg-mint",
  },
  {
    title: ["Copy ", "text"],
    text: "Drag over a message to copy its text. QR codes and links are read too, all on your iPhone.",
    more: "text", src: "/screens/text.jpg", pos: "50% 30%", alt: "Text copied from a message", ground: "bg-blush",
  },
];

const notes: { title: [string, string]; text: string; ground: string }[] = [
  {
    title: ["From the ", "share sheet"],
    text: "Take a screenshot, tap Share, then Edit in Shott. The full editor opens right there, with backdrops and redaction.",
    ground: "bg-lavender",
  },
  {
    title: ["Everything ", "included"],
    text: "Every backdrop and tool is yours. No subscription, no in-app purchase, no watermark.",
    ground: "bg-mustard",
  },
  {
    title: ["Private by ", "design"],
    text: "Images never leave your iPhone. Shott only counts anonymous usage and crashes, and one switch in Settings turns that off.",
    ground: "bg-sage",
  },
];

function Headline({ parts, className = "" }: { parts: [string, string]; className?: string }) {
  return (
    <span className={className}>
      <span className="font-light">{parts[0]}</span>
      <span className="font-extrabold">{parts[1]}</span>
    </span>
  );
}

function More({ id }: { id: string }) {
  return (
    <a href={`/support/#${id}`} className="inline-flex items-center gap-1 text-sm font-semibold underline-offset-4 hover:underline">
      Learn more <ArrowRightIcon className="size-4" />
    </a>
  );
}

export function Home() {
  return (
    <main>
      <section id="overview" className="mx-auto max-w-6xl px-4 pt-12 sm:px-6 sm:pt-20">
        <p className="text-sm font-semibold text-muted-foreground">An iPhone app</p>
        <h1 className="mt-3 max-w-3xl text-5xl tracking-tight text-balance sm:text-7xl">
          <Headline parts={["Make your screenshot ", "beautiful"]} />
        </h1>
        <p className="mt-5 max-w-xl text-lg text-muted-foreground sm:text-xl">
          Open your latest screenshot, add a backdrop, hide what is private, then copy. All on your iPhone.
        </p>
        <div className="mt-8 flex flex-wrap gap-3">
          <a
            href={TESTFLIGHT_URL}
            className="inline-flex h-12 items-center rounded-full bg-primary px-6 font-bold text-primary-foreground shadow-lg shadow-black/15 transition-transform active:scale-95"
          >
            Join the TestFlight beta
          </a>
          <a
            href="#features"
            className="inline-flex h-12 items-center rounded-full bg-card px-6 font-semibold shadow-md shadow-black/5 transition-transform active:scale-95"
          >
            See features
          </a>
        </div>
        <div className="mt-12 overflow-hidden rounded-[2rem] bg-lavender px-3 pt-6 sm:px-10 sm:pt-10">
          <div className="mx-auto grid max-w-4xl grid-cols-3 gap-3 sm:gap-8">
            {phones.map((p, i) => (
              <img
                key={p.src}
                src={p.src}
                width="640"
                height="1391"
                alt={p.alt}
                className={`block h-auto w-full rounded-t-2xl shadow-xl shadow-black/15 sm:rounded-t-[2rem] ${i === 1 ? "mt-6 sm:mt-10" : ""}`}
              />
            ))}
          </div>
        </div>
      </section>

      <section id="features" className="mx-auto max-w-6xl px-4 pt-16 sm:px-6 sm:pt-24">
        <h2 className="text-4xl tracking-tight sm:text-5xl">
          <Headline parts={["What Shott ", "does"]} />
        </h2>
        <p className="mt-3 max-w-xl text-lg text-muted-foreground">Open, beautify or hide, then copy. Five taps or fewer.</p>
        <div className="mt-8 grid gap-4 sm:grid-cols-2">
          {features.map((f) => (
            <article key={f.more} className={`flex flex-col overflow-hidden rounded-[2rem] ${f.ground}`}>
              <div className="h-80 overflow-hidden px-8 pt-8 sm:h-96">
                <img
                  src={f.src}
                  width="640"
                  height="1391"
                  alt={f.alt}
                  className="size-full rounded-t-3xl object-cover shadow-xl shadow-black/15"
                  style={{ objectPosition: f.pos }}
                />
              </div>
              <div className="flex flex-1 flex-col gap-2 bg-card p-7">
                <h3 className="text-2xl tracking-tight">
                  <Headline parts={f.title} />
                </h3>
                <p className="text-base text-muted-foreground">{f.text}</p>
                <div className="mt-auto pt-2">
                  <More id={f.more} />
                </div>
              </div>
            </article>
          ))}
        </div>

        <div className="mt-4 grid gap-4 md:grid-cols-3">
          {notes.map((n) => (
            <article key={n.title.join("")} className={`rounded-[2rem] p-7 ${n.ground}`}>
              <h3 className="text-2xl tracking-tight">
                <Headline parts={n.title} />
              </h3>
              <p className="mt-2 text-base opacity-80">{n.text}</p>
            </article>
          ))}
        </div>
      </section>
    </main>
  );
}
