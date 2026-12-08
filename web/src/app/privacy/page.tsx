import type { Metadata } from "next";
import { Footer, Header } from "@/components/shell";
import { site } from "@/lib/site";

export const metadata: Metadata = {
  title: "Privacy policy",
  description: "What the Rackside app and account service store about you, and what they never receive.",
  alternates: { canonical: "/privacy" },
};

const updated = "December 8, 2026";

const sections: { title: string; body: (string | string[])[] }[] = [
  {
    "title": "The app",
    "body": [
      "The Rackside app talks to your servers directly from your Mac over SSH. Your server list, host names, IP addresses, host keys, commands and files stay on your Mac and are never sent to us.",
      "Passwords and key passphrases are stored in the macOS Keychain. Private keys stay in the files where you keep them.",
      "If you do not sign in, the app never contacts our service.",
      "Once a day the app asks this website whether a newer version exists, and downloads an update from GitHub if you accept it. The request carries the app version and nothing about you or your servers. You can switch it off in the Rackside menu."
    ]
  },
  {
    "title": "What an account stores",
    "body": [
      "Creating an account is optional. If you create one, we store:",
      [
        "Your name and email address",
        "A hash of your password, or your GitHub account ID if you sign in with GitHub",
        "The names of the Macs you signed in on, and when each was last used",
        "Session tokens, stored as hashes"
      ],
      "We use this only to sign you in and to tell the app how many servers your account may hold."
    ]
  },
  {
    "title": "Signing in with GitHub",
    "body": [
      "If you choose GitHub, we receive your GitHub account ID, your name and your primary verified email address. We do not get access to your repositories or anything else, and we do not keep the access token after signing you in."
    ]
  },
  {
    "title": "Email",
    "body": [
      "We email you only to confirm your address and when you ask to reset your password. There is no newsletter and no marketing email."
    ]
  },
  {
    "title": "Cookies",
    "body": [
      "The website sets one cookie that keeps you signed in, and a short-lived one while you sign in with GitHub. There are no advertising or tracking cookies."
    ]
  },
  {
    "title": "Others who process data",
    "body": [
      "The website and the account service run on a server we rent. GitHub hosts the source code and the downloads, and is involved if you sign in with it. We do not sell or share your data with anyone else."
    ]
  },
  {
    "title": "Keeping and deleting",
    "body": [
      "We keep your account until you ask us to delete it. To delete it, open an issue on GitHub or write to the address you get our emails from, and we will remove the account and everything attached to it.",
      "Backups of the account database are kept for 30 days and then deleted."
    ]
  },
  {
    "title": "Changes",
    "body": [
      "If this policy changes, the date at the top changes with it, and the history is public in the project's repository."
    ]
  }
];

export default function PrivacyPage() {
  return (
    <>
      <Header />
      <main className="mx-auto w-full max-w-2xl flex-1 px-5 py-16 sm:py-20">
        <p className="font-mono text-[11px] tracking-[0.16em] text-faint uppercase">Last updated {updated}</p>
        <h1 className="display mt-4 text-4xl font-bold sm:text-5xl">Privacy policy</h1>
        <p className="mt-5 text-[17px] text-muted text-pretty">The short version: your servers and credentials never leave your Mac. An account stores your name and email address, and nothing about what you run.</p>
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
