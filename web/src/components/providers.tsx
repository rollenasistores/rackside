import { MarkGithubIcon } from "@primer/octicons-react";
import { api } from "@/lib/api";
import { oauthErrors, type Provider } from "@/lib/oauth";

function GoogleMark() {
  return (
    <svg width="16" height="16" viewBox="0 0 48 48" aria-hidden="true">
      <path fill="#EA4335" d="M24 9.5c3.5 0 6.6 1.2 9.1 3.6l6.8-6.8C35.8 2.4 30.3 0 24 0 14.6 0 6.5 5.4 2.6 13.2l7.9 6.1C12.4 13.6 17.7 9.5 24 9.5z" />
      <path fill="#4285F4" d="M46.6 24.5c0-1.6-.1-3.1-.4-4.5H24v9h12.7c-.6 3-2.2 5.5-4.7 7.2l7.6 5.9c4.500-4.100 7-10.200 7-17.600z" />
      <path fill="#FBBC05" d="M10.5 28.7c-.5-1.500-.8-3-.8-4.700s.3-3.200.8-4.700l-7.900-6.100C1 16.500 0 20.100 0 24s1 7.500 2.600 10.800l7.900-6.100z" />
      <path fill="#34A853" d="M24 48c6.5 0 11.9-2.100 15.900-5.800l-7.600-5.900c-2.100 1.400-4.800 2.300-8.300 2.300-6.300 0-11.600-4.200-13.500-9.900l-7.900 6.100C6.500 42.600 14.600 48 24 48z" />
    </svg>
  );
}

const labels: Record<Provider, { name: string; mark: React.ReactNode }> = {
  github: { name: "GitHub", mark: <MarkGithubIcon size={16} /> },
  google: { name: "Google", mark: <GoogleMark /> },
};

/** "Continue with GitHub / Google", for the providers the service has set up. Nothing when none are. */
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
