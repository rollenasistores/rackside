import type { Metadata } from "next";
import { Footer, Header } from "@/components/shell";
import { site } from "@/lib/site";

export const metadata: Metadata = {
  title: "Terms of use",
  description: "The terms for using the Rackside app, website and account service.",
  alternates: { canonical: "/terms" },
};

const updated = "December 8, 2026";

const sections: { title: string; body: (string | string[])[] }[] = [
  {
    "title": "The software",
    "body": [
      "Rackside is open source software under the MIT license. You may use, copy, change and share it under that license, which is included in the repository.",
      "The software is provided as is, without warranty of any kind. You use it at your own risk."
    ]
  },
  {
    "title": "Your servers",
    "body": [
      "Rackside runs commands on servers with the access you give it, including commands that stop services, delete files and change users. You are responsible for what you do with it and for having permission to manage the servers you connect to.",
      "Keep backups. We are not liable for data loss, downtime or damage that results from using the app."
    ]
  },
  {
    "title": "Accounts",
    "body": [
      "An account is free and lifts the limit on how many servers the app holds. Give an email address you control and keep your password to yourself. You are responsible for what happens under your account.",
      "We may suspend an account that is used to abuse or attack the service."
    ]
  },
  {
    "title": "The service",
    "body": [
      "We try to keep the website and the account service running, but we do not promise that they always will be. The app keeps working with the servers you already added if the service is unreachable, for up to 30 days at a time.",
      "The limits and features of free accounts may change. If they do, we will say so on this website."
    ]
  },
  {
    "title": "Acceptable use",
    "body": [
      "Do not use Rackside or the service to access systems you are not allowed to access, or to break the law."
    ]
  },
  {
    "title": "Changes",
    "body": [
      "If these terms change, the date at the top changes with it, and the history is public in the project's repository. Continuing to use an account after a change means you accept it."
    ]
  }
];

export default function TermsPage() {
  return (
    <>
      <Header />
      <main className="mx-auto w-full max-w-2xl flex-1 px-5 py-16 sm:py-20">
        <p className="font-mono text-[11px] tracking-[0.16em] text-faint uppercase">Last updated {updated}</p>
        <h1 className="display mt-4 text-4xl font-bold sm:text-5xl">Terms of use</h1>
        <p className="mt-5 text-[17px] text-muted text-pretty">Plain terms for a free, open source tool.</p>
        {sections.map((section) => (
          <section key={section.title} className="mt-11">
            <h2 className="text-xl font-semibold tracking-tight">{section.title}</h2>
            {section.body.map((block, index) =>
              Array.isArray(block) ? (
                <ul key={index} className="mt-3 list-disc space-y-1.5 pl-5 text-[15px] text-muted marker:text-faint">
                  {block.map((item) => (
                    <li key={item}>{item}</li>
                  ))}
                </ul>
              ) : (
                <p key={index} className="mt-3 text-[15px] text-muted text-pretty">
                  {block}
                </p>
              ),
            )}
          </section>
        ))}
        <p className="mt-12 text-[15px] text-muted">
          Questions? Open an issue at{" "}
          <a href={`${site.repo}/issues`} className="text-foreground underline underline-offset-4">
            {site.repo.replace("https://", "")}
          </a>
          .
        </p>
      </main>
      <Footer />
    </>
  );
}
