"use client";

import { useActionState } from "react";
import type { FormState } from "@/lib/actions";

type Field = { name: string; label: string; type?: string; autoComplete?: string; hint?: string };

export function AccountForm({
  action,
  fields,
  submit,
  next,
  hidden,
}: {
  action: (state: FormState, form: FormData) => Promise<FormState>;
  fields: Field[];
  submit: string;
  next?: string;
  hidden?: Record<string, string>;
}) {
  const [state, formAction, pending] = useActionState(action, {});

  if (state.done) {
    return (
      <p role="status" className="rounded-lg border border-line bg-raised px-4 py-3 text-[15px] text-pretty">
        {state.done}
      </p>
    );
  }

  return (
    <form action={formAction} className="flex flex-col gap-4">
      {next ? <input type="hidden" name="next" value={next} /> : null}
      {Object.entries(hidden ?? {}).map(([name, value]) => (
        <input key={name} type="hidden" name={name} value={value} />
      ))}
      {fields.map((field) => {
        const error = state.errors?.[field.name]?.[0];
        return (
          <label key={field.name} className="flex flex-col gap-1.5 text-sm">
            <span className="font-medium">{field.label}</span>
            <input
              name={field.name}
              type={field.type ?? "text"}
              autoComplete={field.autoComplete}
              defaultValue={state.values?.[field.name]}
              required
              aria-invalid={error ? true : undefined}
              aria-describedby={error ? `${field.name}-error` : undefined}
              className="input"
            />
            {error ? (
              <span id={`${field.name}-error`} className="text-[13px] text-danger">
                {error}
              </span>
            ) : field.hint ? (
              <span className="text-[13px] text-muted">{field.hint}</span>
            ) : null}
          </label>
        );
      })}
      {state.message && !Object.keys(state.errors ?? {}).length ? (
        <p role="alert" className="text-sm text-danger">
          {state.message}
        </p>
      ) : null}
      <button type="submit" disabled={pending} className="button-primary mt-1">
        {pending ? "One moment…" : submit}
      </button>
    </form>
  );
}

export function ApproveForm({
  action,
  hidden,
  label,
}: {
  action: (state: FormState, form: FormData) => Promise<FormState>;
  hidden: Record<string, string>;
  label: string;
}) {
  const [state, formAction, pending] = useActionState(action, {});
  return (
    <form action={formAction} className="flex flex-col gap-3">
      {Object.entries(hidden).map(([name, value]) => (
        <input key={name} type="hidden" name={name} value={value} />
      ))}
      {state.message ? (
        <p role="alert" className="text-sm text-danger">
          {state.message}
        </p>
      ) : null}
      <button type="submit" disabled={pending} className="button-primary">
        {pending ? "Opening Rackside…" : label}
      </button>
    </form>
  );
}
