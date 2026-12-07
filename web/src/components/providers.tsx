import { MarkGithubIcon } from "@primer/octicons-react";
import { api } from "@/lib/api";
import { oauthErrors, type Provider } from "@/lib/oauth";

const labels: Record<Provider, { name: string; mark: React.ReactNode }> = {
  github: { name: "GitHub", mark: <MarkGithubIcon size={16} /> },
};

/** "Continue with GitHub", when the service has it set up. Nothing when it has not. */
export async function ProviderButtons({ next, error }: { next: string; error?: string }) {
  const result = await api<{ providers: Provider[] }>("/oauth/providers");
  const enabled = result.ok ? result.data.providers.filter((provider) => provider in labels) : [];
  const message = error ? (oauthErrors[error] ?? oauthErrors.failed) : null;
  if (!enabled.length && !message) return null;

  return (
    <div className="mb-6">
      {message ? (
        <p role="alert" className="mb-4 text-sm text-danger">
          {message}
        </p>
      ) : null}
      {enabled.length ? (
        <>
          <div className="flex flex-col gap-2.5">
            {enabled.map((provider) => (
              // A plain link: this leaves the site, so it must not be prefetched or handled by the router.
              <a
                key={provider}
                href={`/auth/${provider}?${new URLSearchParams({ next })}`}
                className="button-secondary w-full"
              >
                {labels[provider].mark}
                Continue with {labels[provider].name}
              </a>
            ))}
          </div>
          <p className="mt-6 flex items-center gap-3 font-mono text-[11px] tracking-[0.16em] text-faint uppercase">
            <span className="h-px flex-1 bg-line" />
            or with email
            <span className="h-px flex-1 bg-line" />
          </p>
        </>
      ) : null}
    </div>
  );
}
