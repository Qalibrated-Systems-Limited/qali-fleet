/**
 * A database error as a sentence for the person who caused it. Never the
 * SQL statement or a stack.
 */
const CONSTRAINT_MESSAGES: Record<string, string> = {
  users_email_uq: "That email already has an account on this server.",
  users_role_valid: "That is not one of the roles.",
  users_email_present: "Check the email address.",
  users_name_present: "Write the person's name.",
};

type PgError = { code?: string; constraint_name?: string; constraint?: string; message?: string; cause?: unknown };

function rootCause(err: unknown): PgError {
  let e = err as PgError;
  for (let i = 0; i < 5 && e?.cause; i++) e = e.cause as PgError;
  return e ?? {};
}

export function userMessage(err: unknown, fallback = "Something went wrong. Try again."): string {
  const root = rootCause(err);
  const constraint = root.constraint_name ?? root.constraint;
  if (constraint && CONSTRAINT_MESSAGES[constraint]) return CONSTRAINT_MESSAGES[constraint];
  switch (root.code) {
    case "23505":
      return "That value is already in use.";
    case "23503":
      return "That refers to something that does not exist, or is still in use.";
    case "23514":
      return "That combination of values is not allowed.";
    case "23502":
      return "A required value is missing.";
  }
  // A RAISE from our own SQL is written for the reader; any other database
  // error is not, and is logged instead.
  if (root.code === "P0001" && root.message) return root.message;
  if (root.code) {
    console.error("[db]", err);
    return fallback;
  }
  const message = ((err as Error)?.message ?? "").trim();
  if (!message || message.startsWith("Failed query:")) return fallback;
  return message;
}
