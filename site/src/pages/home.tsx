import { ArrowRightIcon } from "lucide-react";

import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Card, CardContent, CardDescription, CardFooter, CardHeader, CardTitle } from "@/components/ui/card";
import { TESTFLIGHT_URL } from "@/routes";

const phones = [
  { src: "/screens/home.jpg", alt: "Shott home screen with an Edit latest screenshot button" },
  { src: "/screens/editor.jpg", alt: "A screenshot on a pink and yellow gradient in the Shott editor" },
  { src: "/screens/backdrop.jpg", alt: "The Shott backdrop panel with 18 gradients" },
];

const features = [
  { title: "Open a screenshot", text: "Open your newest screenshot in one tap. Or paste an image, pick one from Photos, or open a file.", more: "open", src: "/screens/home.jpg", pos: "50% 10%", alt: "Open a screenshot in Shott" },
  { title: "Backdrops", text: "Choose from 8 solid colors and 18 gradients, linear or mesh. Pro adds mesh gradients and 8 wallpapers.", more: "pro", src: "/screens/backdrop.jpg", pos: "50% 68%", alt: "Backdrops in Shott" },
  { title: "Spacing and shadow", text: "Set padding, shadow, inset, and the outer and inner corner radius with sliders. Pick auto, 1:1, 4:5, 9:16, or 16:9.", more: "adjust", src: "/screens/adjust.jpg", pos: "50% 92%", alt: "Spacing and shadow in Shott" },
  { title: "Crop", text: "Crop freely or lock an aspect. Zoom up to 16x to check every pixel. Undo and redo each change.", more: "crop", src: "/screens/crop.jpg", pos: "50% 88%", alt: "Crop in Shott" },
  { title: "Copy, save, share", text: "Copy a full-resolution PNG, save it to Photos, or share it. Nothing is watermarked.", more: "export", src: "/screens/editor.jpg", pos: "50% 42%", alt: "Copy, save, share in Shott" },
];

function More({ id }: { id: string }) {
  return (
    <Button variant="link" size="sm" asChild className="h-auto px-0">
      <a href={`/support/#${id}`}>
        Learn more <ArrowRightIcon />
      </a>
    </Button>
  );
}

export function Home() {
  return (
    <main>
      <section id="overview" className="mx-auto max-w-6xl px-4 pt-12 sm:px-6 sm:pt-20">
        <Badge variant="secondary">iPhone app</Badge>
        <h1 className="mt-4 max-w-3xl text-4xl font-bold tracking-tight text-balance sm:text-6xl">Backdrops for your screenshots.</h1>
        <p className="mt-5 max-w-xl text-lg text-muted-foreground sm:text-xl">
          Open your latest screenshot, put it on a gradient, and copy the result. Shott runs on your iPhone.
        </p>
        <div className="mt-8 flex flex-wrap gap-3">
          <Button size="lg" asChild>
            <a href={TESTFLIGHT_URL}>Join the TestFlight beta</a>
          </Button>
          <Button size="lg" variant="outline" asChild>
            <a href="#features">See features</a>
          </Button>
        </div>
        <Card className="mt-12 gap-0 overflow-hidden bg-muted/50 py-0 pt-4 sm:pt-6">
          <CardContent className="mx-auto grid w-full max-w-5xl grid-cols-3 gap-2.5 px-3 sm:gap-6 sm:px-6">
            {phones.map((p, i) => (
              <img
                key={p.src}
                src={p.src}
                width="640"
                height="1391"
                alt={p.alt}
                className={`block h-auto w-full rounded-t-xl border border-b-0 sm:rounded-t-3xl ${i === 1 ? "mt-6 sm:mt-9" : ""}`}
              />
            ))}
          </CardContent>
        </Card>
      </section>

      <section id="features" className="mx-auto max-w-6xl px-4 pt-16 sm:px-6 sm:pt-24">
        <h2 className="text-3xl font-bold tracking-tight sm:text-4xl">What Shott does</h2>
        <p className="mt-3 max-w-xl text-lg text-muted-foreground">Five steps cover most edits: open, backdrop, adjust, crop, copy.</p>
        <div className="mt-8 grid gap-4 sm:grid-cols-2 lg:grid-cols-6">
          {features.map((f, i) => (
            <Card key={f.title} className={`gap-0 overflow-hidden py-0 ${i < 3 ? "lg:col-span-2" : "lg:col-span-3"}`}>
              <div className="h-80 overflow-hidden border-b bg-muted sm:h-64">
                <img src={f.src} width="640" height="1391" alt={f.alt} className="size-full object-cover" style={{ objectPosition: f.pos }} />
              </div>
              <CardHeader className="pt-6">
                <CardTitle className="text-lg">{f.title}</CardTitle>
                <CardDescription className="text-base">{f.text}</CardDescription>
              </CardHeader>
              <CardFooter className="mt-auto px-6 pt-2 pb-6">
                <More id={f.more} />
              </CardFooter>
            </Card>
          ))}
        </div>

        <div className="mt-4 grid gap-4 md:grid-cols-2 lg:grid-cols-3">
          <Card>
            <CardHeader>
              <CardTitle className="text-lg">Share sheet and Shortcuts</CardTitle>
              <CardDescription className="text-base">
                Choose Edit in Shott in the share sheet to preview an image and copy it. The same action runs in Shortcuts and from Back Tap.
              </CardDescription>
            </CardHeader>
            <CardFooter className="mt-auto">
              <More id="shortcuts" />
            </CardFooter>
          </Card>
          <Card>
            <CardHeader>
              <CardTitle className="text-lg">Private</CardTitle>
              <CardDescription className="text-base">
                Images are processed on your iPhone and never uploaded. Shott has no account, no ads, and no tracking. It shares anonymous usage counts, which Settings turns off. It asks for Photos access only when you tap Edit latest screenshot.
              </CardDescription>
            </CardHeader>
            <CardFooter className="mt-auto">
              <Button variant="link" size="sm" asChild className="h-auto px-0">
                <a href="/privacy/">
                  Read the privacy policy <ArrowRightIcon />
                </a>
              </Button>
            </CardFooter>
          </Card>
          <Card>
            <CardHeader>
              <Badge variant="outline" className="mb-1">One purchase</Badge>
              <CardTitle className="text-lg">Shott Pro</CardTitle>
              <CardDescription className="text-base">
                Solid colors, linear gradients, crop, copy, save, and share work without paying. Pro is one purchase with no subscription. It unlocks mesh gradients, 8 wallpapers, and a default backdrop for new screenshots.
              </CardDescription>
            </CardHeader>
            <CardFooter className="mt-auto">
              <Button variant="link" size="sm" asChild className="h-auto px-0">
                <a href="/terms/">
                  Read the terms <ArrowRightIcon />
                </a>
              </Button>
            </CardFooter>
          </Card>
        </div>
      </section>
    </main>
  );
}
