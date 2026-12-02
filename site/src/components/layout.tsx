import type { ReactNode } from "react";

import { Button } from "@/components/ui/button";
import { Separator } from "@/components/ui/separator";
import { CONTACT_EMAIL } from "@/routes";

const nav = [
  { href: "/#overview", label: "Overview" },
  { href: "/#features", label: "Features" },
  { href: "/support/", label: "Support" },
  { href: "/privacy/", label: "Privacy" },
  { href: "/terms/", label: "Terms" },
];

function Header() {
  return (
    <header className="sticky top-0 z-10 bg-background/95 shadow-sm shadow-black/5">
      <div className="mx-auto flex max-w-6xl flex-wrap items-center justify-between gap-x-4 px-4 py-2 sm:px-6">
        <a href="/" className="flex items-center gap-2 text-lg font-semibold tracking-tight">
          <img src="/favicon.png" width="24" height="24" alt="" className="size-6 rounded-md" />
          Shott
        </a>
        <nav aria-label="Primary" className="-mx-2.5 flex w-full items-center justify-between sm:mx-0 sm:w-auto sm:justify-end">
          {nav.map((item) => (
            <Button key={item.href} variant="ghost" size="sm" asChild className="px-2.5 text-muted-foreground hover:text-foreground">
              <a href={item.href}>{item.label}</a>
            </Button>
          ))}
        </nav>
      </div>
    </header>
  );
}

function Footer() {
  return (
    <footer className="mt-16">
      <Separator />
      <div className="mx-auto flex max-w-6xl flex-wrap items-center justify-between gap-x-6 gap-y-3 px-4 py-8 text-sm text-muted-foreground sm:px-6">
        <span>
          Shott is an iPhone app by{" "}
          <a href="https://github.com/duyet/shott" className="underline underline-offset-4 hover:text-foreground">
            duyet
          </a>
          .{" "}
          <a href={`mailto:${CONTACT_EMAIL}`} className="underline underline-offset-4 hover:text-foreground">
            {CONTACT_EMAIL}
          </a>
        </span>
        <nav aria-label="Footer" className="flex flex-wrap gap-x-5 gap-y-2">
          <a href="/support/" className="hover:text-foreground">Support</a>
          <a href="/privacy/" className="hover:text-foreground">Privacy</a>
          <a href="/terms/" className="hover:text-foreground">Terms</a>
          <a href="https://github.com/duyet/shott/issues" className="hover:text-foreground">GitHub</a>
        </nav>
      </div>
    </footer>
  );
}

export function Layout({ children }: { children: ReactNode }) {
  return (
    <div className="flex min-h-svh flex-col">
      <Header />
      <div className="flex-1">{children}</div>
      <Footer />
    </div>
  );
}

export function DocPage({ title, meta, intro, children }: { title: string; meta?: string; intro: ReactNode; children?: ReactNode }) {
  return (
    <main className="mx-auto max-w-2xl px-4 pt-12 sm:px-6 sm:pt-16">
      <h1 className="text-4xl font-bold tracking-tight text-balance sm:text-5xl">{title}</h1>
      {meta ? <p className="mt-3 text-sm text-muted-foreground">{meta}</p> : null}
      <p className="mt-4 text-lg text-muted-foreground">{intro}</p>
      {children}
    </main>
  );
}

export function DocSection({ title, children }: { title: string; children: ReactNode }) {
  return (
    <section className="mt-10 space-y-3 [&_a]:underline [&_a]:underline-offset-4 [&_a:hover]:text-primary [&_ul]:list-disc [&_ul]:space-y-2 [&_ul]:pl-5">
      <h2 className="text-xl font-semibold tracking-tight">{title}</h2>
      {children}
    </section>
  );
}

export function ContactLink() {
  return (
    <a href={`mailto:${CONTACT_EMAIL}`} className="underline underline-offset-4 hover:text-primary">
      {CONTACT_EMAIL}
    </a>
  );
}
