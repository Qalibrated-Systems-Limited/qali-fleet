-- ============================================================================
-- QALIFLEET: THE FIRST SCHEMA
--
-- The QaliFleet server's own database, apart from QaliSuite. Every company's
-- rows are kept apart by ROW LEVEL SECURITY: the app connects as a role that
-- does not own the tables (DB_APP_ROLE), and each request sets the company on
-- its transaction (app.company_id). With no company set a table returns
-- nothing, so a forgotten scope fails closed.
--
--   companies          one fleet operator per row
--   users              office staff and drivers; one company each
--   audit_log          who did what, append-only
--   mobile_devices     phones (shared company phones, personal phones)
--   mobile_pins        drivers' PINs for shared phones
--   mobile_sessions    phone sign-ins, one row per refresh token
--   fleet_mobile_setup the fleet every phone starts from (vehicles, drivers,
--                      documents, settings), versioned
--   fleet_mobile_events what phones and the office record, in order
--
-- The phone and fleet tables are those QaliSuite had (migrations
-- 20261218T091450 and 20261222T121500), so its fleet setup file loads here.
-- ============================================================================

CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE TABLE "companies" (
  "id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
  "name" text NOT NULL,
  "slug" text NOT NULL UNIQUE,
  "is_active" boolean NOT NULL DEFAULT true,
  -- How many active people (office and drivers) the company may have; null is no limit.
  "max_users" integer,
  "created_at" timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT "companies_name_present" CHECK (length(btrim("name")) > 0)
);

ALTER TABLE "companies" ENABLE ROW LEVEL SECURITY;
ALTER TABLE "companies" FORCE ROW LEVEL SECURITY;
CREATE POLICY tenant_isolation ON "companies"
  USING (id = NULLIF(current_setting('app.company_id', true), '')::uuid)
  WITH CHECK (id = NULLIF(current_setting('app.company_id', true), '')::uuid);

CREATE TABLE "users" (
  "id" text PRIMARY KEY NOT NULL,
  "company_id" uuid NOT NULL REFERENCES "companies"("id") ON DELETE CASCADE,
  "name" text NOT NULL,
  "email" text NOT NULL,
  "role" text NOT NULL,
  "status" text NOT NULL DEFAULT 'active',
  -- bcrypt. Null for a driver who signs in only with a PIN on a company phone.
  "password_hash" text,
  -- Bumped when a password or role changes or the person is deactivated:
  -- every office cookie and phone session issued before then stops working.
  "token_version" integer NOT NULL DEFAULT 0,
  "must_change_password" boolean NOT NULL DEFAULT false,
  "phone" text NOT NULL DEFAULT '',
  "last_sign_in_at" timestamp with time zone,
  "created_by_id" text,
  "created_by_name" text,
  "created_at" timestamp with time zone NOT NULL DEFAULT now(),
  "updated_at" timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT "users_status_valid" CHECK ("status" IN ('active', 'inactive')),
  CONSTRAINT "users_role_valid" CHECK ("role" IN (
    'Admin', 'Fleet Manager', 'Operations Manager', 'Managing Director',
    'Accountant', 'Finance Manager', 'Driver'
  )),
  CONSTRAINT "users_name_present" CHECK (length(btrim("name")) > 0),
  CONSTRAINT "users_email_present" CHECK (position('@' in "email") > 1)
);

-- An email is one person on the whole server: it is how they sign in.
CREATE UNIQUE INDEX "users_email_uq" ON "users" (lower("email"));
CREATE INDEX "users_company_idx" ON "users" ("company_id", "status");

ALTER TABLE "users" ENABLE ROW LEVEL SECURITY;
ALTER TABLE "users" FORCE ROW LEVEL SECURITY;
CREATE POLICY tenant_isolation ON "users"
  USING (company_id = NULLIF(current_setting('app.company_id', true), '')::uuid)
  WITH CHECK (company_id = NULLIF(current_setting('app.company_id', true), '')::uuid);

-- Signing in, before the company is known: the one row for this email, read only.
CREATE POLICY sign_in_lookup ON "users"
  FOR SELECT
  USING (lower(email) = NULLIF(current_setting('app.sign_in_email', true), ''));

-- Taking an email anywhere on the server must be refused, not hidden: this
-- answers "is it taken" without showing whose it is. It reads through the
-- sign-in lookup policy, and puts the setting back.
CREATE FUNCTION email_taken(addr text) RETURNS boolean
  LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = public
  AS $$
  DECLARE
    prior text := current_setting('app.sign_in_email', true);
    found boolean;
  BEGIN
    PERFORM set_config('app.sign_in_email', lower(btrim(addr)), true);
    SELECT EXISTS (SELECT 1 FROM users WHERE lower(email) = lower(btrim(addr))) INTO found;
    PERFORM set_config('app.sign_in_email', COALESCE(prior, ''), true);
    RETURN found;
  END
  $$;

CREATE TABLE "audit_log" (
  "id" bigserial PRIMARY KEY,
  "company_id" uuid REFERENCES "companies"("id") ON DELETE CASCADE,
  "actor_id" text,
  "action" text NOT NULL,
  "entity_table" text,
  "entity_id" text,
  "summary" text,
  "ip" text,
  "user_agent" text,
  "at" timestamp with time zone NOT NULL DEFAULT now()
);
CREATE INDEX "audit_log_company_idx" ON "audit_log" ("company_id", "at" DESC);

-- Written by audit_note() only: a failed sign-in has no company to scope to yet.
-- Not FORCEd, so audit_note (run as the owner) can write it; the app role reads
-- its own company's rows and cannot write directly (no INSERT policy).
ALTER TABLE "audit_log" ENABLE ROW LEVEL SECURITY;
CREATE POLICY tenant_read ON "audit_log"
  FOR SELECT
  USING (company_id = NULLIF(current_setting('app.company_id', true), '')::uuid);

CREATE FUNCTION audit_note(
  p_action text, p_table text, p_entity text, p_summary text,
  p_ip text, p_ua text, p_company uuid, p_actor text
) RETURNS void
  LANGUAGE sql VOLATILE SECURITY DEFINER SET search_path = public
  AS $$
    INSERT INTO audit_log (company_id, actor_id, action, entity_table, entity_id, summary, ip, user_agent)
    VALUES (
      COALESCE(p_company, NULLIF(current_setting('app.company_id', true), '')::uuid),
      COALESCE(p_actor, NULLIF(current_setting('app.user_id', true), '')),
      p_action, p_table, p_entity, left(p_summary, 1000), p_ip, left(p_ua, 300)
    )
  $$;

-- ─────────────────────────────────────────────────────────────────────────────
-- PHONES (as QaliSuite's 20261218T091450)
-- ─────────────────────────────────────────────────────────────────────────────

CREATE TABLE "mobile_devices" (
  "id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
  "company_id" uuid NOT NULL REFERENCES "companies"("id") ON DELETE CASCADE,
  "label" text NOT NULL,
  "kind" text NOT NULL,
  "assigned_user_id" text REFERENCES "users"("id") ON DELETE SET NULL,
  "status" text NOT NULL DEFAULT 'pending',
  "enrolment_code_hash" text,
  "enrolment_expires_at" timestamp with time zone,
  "secret_hash" text,
  "platform" text NOT NULL DEFAULT '',
  "model" text NOT NULL DEFAULT '',
  "app_version" text NOT NULL DEFAULT '',
  "enrolled_at" timestamp with time zone,
  "last_seen_at" timestamp with time zone,
  "revoked_at" timestamp with time zone,
  "revoked_by_id" text,
  "revoked_by_name" text,
  "revoke_reason" text NOT NULL DEFAULT '',
  "created_by_id" text,
  "created_by_name" text,
  "created_at" timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT "mobile_devices_kind_valid" CHECK ("kind" IN ('shared', 'personal')),
  CONSTRAINT "mobile_devices_status_valid" CHECK ("status" IN ('pending', 'active', 'revoked')),
  CONSTRAINT "mobile_devices_label_present" CHECK (length(btrim("label")) > 0),
  -- A pending device is waiting for its code; an active one has its secret.
  CONSTRAINT "mobile_devices_pending_has_code"
    CHECK ("status" <> 'pending' OR ("enrolment_code_hash" IS NOT NULL AND "enrolment_expires_at" IS NOT NULL)),
  CONSTRAINT "mobile_devices_active_has_secret"
    CHECK ("status" <> 'active' OR "secret_hash" IS NOT NULL),
  -- A personal device belongs to one person. (SET NULL on a deleted user is
  -- not reachable for a personal device: users are deactivated, not deleted.)
  CONSTRAINT "mobile_devices_personal_has_user"
    CHECK ("kind" <> 'personal' OR "assigned_user_id" IS NOT NULL)
);

CREATE UNIQUE INDEX "mobile_devices_enrolment_code_uq"
  ON "mobile_devices" ("enrolment_code_hash") WHERE "enrolment_code_hash" IS NOT NULL;
CREATE UNIQUE INDEX "mobile_devices_secret_uq"
  ON "mobile_devices" ("secret_hash") WHERE "secret_hash" IS NOT NULL;
CREATE INDEX "mobile_devices_company_idx" ON "mobile_devices" ("company_id", "status");

CREATE TABLE "mobile_pins" (
  "company_id" uuid NOT NULL REFERENCES "companies"("id") ON DELETE CASCADE,
  "user_id" text NOT NULL REFERENCES "users"("id") ON DELETE CASCADE,
  "pin_hash" text NOT NULL,
  "failed_attempts" integer NOT NULL DEFAULT 0,
  "locked_until" timestamp with time zone,
  "set_by_id" text,
  "set_by_name" text,
  "updated_at" timestamp with time zone NOT NULL DEFAULT now(),
  PRIMARY KEY ("company_id", "user_id"),
  CONSTRAINT "mobile_pins_failed_attempts_valid" CHECK ("failed_attempts" >= 0)
);

CREATE TABLE "mobile_sessions" (
  "id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
  "company_id" uuid NOT NULL REFERENCES "companies"("id") ON DELETE CASCADE,
  "user_id" text NOT NULL REFERENCES "users"("id") ON DELETE CASCADE,
  "device_id" uuid NOT NULL REFERENCES "mobile_devices"("id") ON DELETE CASCADE,
  -- Every token rotated from one sign-in shares a family. Reuse revokes it all.
  "family_id" uuid NOT NULL,
  "refresh_hash" text NOT NULL,
  -- users.token_version when issued. Bumping the user's version ends it.
  "token_version" integer NOT NULL,
  "method" text NOT NULL,
  "created_at" timestamp with time zone NOT NULL DEFAULT now(),
  "expires_at" timestamp with time zone NOT NULL,
  "rotated_at" timestamp with time zone,
  "replaced_by_id" uuid,
  "revoked_at" timestamp with time zone,
  "revoke_reason" text NOT NULL DEFAULT '',
  CONSTRAINT "mobile_sessions_method_valid" CHECK ("method" IN ('password', 'pin'))
);

CREATE UNIQUE INDEX "mobile_sessions_refresh_uq" ON "mobile_sessions" ("refresh_hash");
CREATE INDEX "mobile_sessions_family_idx" ON "mobile_sessions" ("family_id");
CREATE INDEX "mobile_sessions_user_idx" ON "mobile_sessions" ("company_id", "user_id");
CREATE INDEX "mobile_sessions_device_idx" ON "mobile_sessions" ("device_id");

-- ─────────────────────────────────────────────────────────────────────────────
-- ROW LEVEL SECURITY
-- ─────────────────────────────────────────────────────────────────────────────

ALTER TABLE "mobile_devices" ENABLE ROW LEVEL SECURITY;
ALTER TABLE "mobile_devices" FORCE ROW LEVEL SECURITY;
CREATE POLICY tenant_isolation ON "mobile_devices"
  USING (company_id = NULLIF(current_setting('app.company_id', true), '')::uuid)
  WITH CHECK (company_id = NULLIF(current_setting('app.company_id', true), '')::uuid);

-- A phone redeeming its one-time enrolment code, before it knows its company.
CREATE POLICY enrolment_lookup ON "mobile_devices"
  FOR SELECT
  USING (enrolment_code_hash = NULLIF(current_setting('app.mobile_enrolment_hash', true), ''));

-- A registered phone presenting its device secret.
CREATE POLICY device_lookup ON "mobile_devices"
  FOR SELECT
  USING (secret_hash = NULLIF(current_setting('app.mobile_device_hash', true), ''));

ALTER TABLE "mobile_pins" ENABLE ROW LEVEL SECURITY;
ALTER TABLE "mobile_pins" FORCE ROW LEVEL SECURITY;
CREATE POLICY tenant_isolation ON "mobile_pins"
  USING (company_id = NULLIF(current_setting('app.company_id', true), '')::uuid)
  WITH CHECK (company_id = NULLIF(current_setting('app.company_id', true), '')::uuid);

ALTER TABLE "mobile_sessions" ENABLE ROW LEVEL SECURITY;
ALTER TABLE "mobile_sessions" FORCE ROW LEVEL SECURITY;
CREATE POLICY tenant_isolation ON "mobile_sessions"
  USING (company_id = NULLIF(current_setting('app.company_id', true), '')::uuid)
  WITH CHECK (company_id = NULLIF(current_setting('app.company_id', true), '')::uuid);

-- A refresh: the caller holds the refresh token, which already is this session.
CREATE POLICY refresh_lookup ON "mobile_sessions"
  FOR SELECT
  USING (refresh_hash = NULLIF(current_setting('app.mobile_refresh_hash', true), ''));

-- ─────────────────────────────────────────────────────────────────────────────
-- FLEET RECORDS (as QaliSuite's 20261222T121500)
-- ─────────────────────────────────────────────────────────────────────────────

CREATE TABLE "fleet_mobile_setup" (
  "company_id" uuid PRIMARY KEY REFERENCES "companies"("id") ON DELETE CASCADE,
  "data" jsonb NOT NULL,
  "version" integer NOT NULL DEFAULT 1,
  "updated_by_id" text REFERENCES "users"("id") ON DELETE SET NULL,
  "updated_by_name" text NOT NULL DEFAULT 'System',
  "updated_at" timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT "fleet_mobile_setup_is_object" CHECK (jsonb_typeof("data") = 'object'),
  CONSTRAINT "fleet_mobile_setup_version_positive" CHECK ("version" > 0)
);

CREATE TABLE "fleet_mobile_events" (
  "seq" bigserial PRIMARY KEY,
  "id" uuid NOT NULL,
  "company_id" uuid NOT NULL REFERENCES "companies"("id") ON DELETE CASCADE,
  "kind" text NOT NULL,
  "payload" jsonb NOT NULL,
  "occurred_at" timestamp with time zone NOT NULL,
  "received_at" timestamp with time zone NOT NULL DEFAULT now(),
  "user_id" text REFERENCES "users"("id") ON DELETE SET NULL,
  "user_name" text NOT NULL,
  "user_role" text NOT NULL DEFAULT '',
  "device_id" uuid REFERENCES "mobile_devices"("id") ON DELETE SET NULL,
  CONSTRAINT "fleet_mobile_events_kind_valid" CHECK ("kind" IN (
    'entry', 'drive_start', 'drive_stop',
    'renewal_approve', 'renewal_reject', 'cash_confirm', 'cash_reject'
  )),
  CONSTRAINT "fleet_mobile_events_payload_is_object" CHECK (jsonb_typeof("payload") = 'object')
);
CREATE UNIQUE INDEX "fleet_mobile_events_company_id_uq" ON "fleet_mobile_events" ("company_id", "id");
CREATE INDEX "fleet_mobile_events_company_seq_idx" ON "fleet_mobile_events" ("company_id", "seq");

-- ROW LEVEL SECURITY: the company's own rows, as every tenant table.
ALTER TABLE "fleet_mobile_setup" ENABLE ROW LEVEL SECURITY;
ALTER TABLE "fleet_mobile_setup" FORCE ROW LEVEL SECURITY;
CREATE POLICY tenant_isolation ON "fleet_mobile_setup"
  USING (company_id = NULLIF(current_setting('app.company_id', true), '')::uuid)
  WITH CHECK (company_id = NULLIF(current_setting('app.company_id', true), '')::uuid);

ALTER TABLE "fleet_mobile_events" ENABLE ROW LEVEL SECURITY;
ALTER TABLE "fleet_mobile_events" FORCE ROW LEVEL SECURITY;
CREATE POLICY tenant_isolation ON "fleet_mobile_events"
  USING (company_id = NULLIF(current_setting('app.company_id', true), '')::uuid)
  WITH CHECK (company_id = NULLIF(current_setting('app.company_id', true), '')::uuid);
