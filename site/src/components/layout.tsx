import type { ReactNode } from "react";

import { Doodle } from "@/components/doodles";
import { CONTACT_EMAIL } from "@/routes";

const nav = [
  { href: "/#overview", label: "Overview" },
  { href: "/#features", label: "Features" },
  { href: "/support/", label: "Support" },
  { href: "/privacy/", label: "Privacy" },
  { href: "/terms/", label: "Terms" },
];

/** A heading that mixes a light weight with one bold phrase, like the app's Theme.headline. */
export function Headline({ light, bold, tail = "" }: { light: string; bold: string; tail?: string }) {
  return (
    <>
      <span className="font-light">{light}</span>
      <span className="font-extrabold">{bold}</span>
      {tail ? <span className="font-light">{tail}</span> : null}
    </>
  );
}

/** Splits a plain title so its last word is the bold phrase. */
function TitleHeadline({ title }: { title: string }) {
  const at = title.lastIndexOf(" ") + 1;
  return <Headline light={title.slice(0, at)} bold={title.slice(at)} />;
}

function Header() {
  return (
    <header className="sticky top-0 z-10 px-3 pt-3 sm:px-6">
      <div className="card-soft mx-auto flex max-w-6xl flex-wrap items-center justify-between gap-x-4 rounded-[1.75rem] px-4 py-2 sm:rounded-full sm:px-5">
        <a href="/" className="flex items-center gap-2 text-lg font-extrabold tracking-tight">
          <img src="/favicon.png" width="28" height="28" alt="" className="size-7 rounded-lg" />
          Shott
        </a>
        <nav aria-label="Primary" className="flex w-full items-center justify-between sm:w-auto sm:justify-end sm:gap-1">
          {nav.map((item) => (
            <a
              key={item.href}
              href={item.href}
              className="rounded-full px-1.5 py-1.5 text-sm font-medium text-muted-foreground transition-colors hover:bg-muted hover:text-foreground min-[400px]:px-2.5 sm:px-3"
            >
              {item.label}
            </a>
          ))}
        </nav>
      </div>
    </header>
  );
}

function Footer() {
  const link = "rounded-full px-3 py-1.5 hover:bg-muted hover:text-foreground";
  return (
    <footer className="mt-16 px-3 pb-6 sm:px-6">
      <div className="mx-auto flex max-w-6xl flex-wrap items-center justify-between gap-x-6 gap-y-4 rounded-[2rem] bg-blush px-6 py-7 text-sm sm:px-8">
        <div className="flex items-center gap-4">
          <Doodle name="camera" className="size-14 shrink-0 text-foreground" />
          <span>
            <strong className="block text-base font-extrabold">Shott</strong>
            An iPhone and iPad app by{" "}
            <a href="https://github.com/duyet/shott" className="underline underline-offset-4 hover:text-primary">
              duyet
            </a>
            .{" "}
            <a href={`mailto:${CONTACT_EMAIL}`} className="underline underline-offset-4 hover:text-primary">
              {CONTACT_EMAIL}
            </a>
          </span>
        </div>
        <nav aria-label="Footer" className="-mx-3 flex flex-wrap gap-y-1 font-medium">
          <a href="/pricing/" className={link}>Pricing</a>
          <a href="/docs/" className={link}>Docs</a>
          <a href="/changelog/" className={link}>Changelog</a>
          <a href="/support/" className={link}>Support</a>
          <a href="/privacy/" className={link}>Privacy</a>
          <a href="/terms/" className={link}>Terms</a>
          <a href="/index.md" className={link}>Markdown</a>
          <a href="https://github.com/duyet/shott/issues" className={link}>GitHub</a>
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
    <main className="mx-auto max-w-2xl px-4 pt-10 sm:px-6 sm:pt-14">
      <div className="relative rounded-[2rem] bg-lavender p-7 sm:p-9">
        <Doodle name="sparkle" className="pointer-events-none absolute -top-3 right-4 size-14 rotate-12 text-foreground sm:size-16" />
        <h1 className="text-4xl tracking-tight text-balance sm:text-5xl">
          <TitleHeadline title={title} />
        </h1>
        {meta ? <p className="mt-3 text-sm opacity-70">{meta}</p> : null}
        <p className="mt-4 text-lg opacity-85 [&_a]:underline [&_a]:underline-offset-4">{intro}</p>
      </div>
      {children}
    </main>
  );
}

export function DocSection({ title, children }: { title: string; children: ReactNode }) {
  return (
    <section className="card-soft mt-4 space-y-3 rounded-[2rem] p-7 [&_a]:underline [&_a]:underline-offset-4 [&_a:hover]:text-primary [&_ul]:list-disc [&_ul]:space-y-2 [&_ul]:pl-5">
      <h2 className="text-xl font-extrabold tracking-tight">{title}</h2>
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
