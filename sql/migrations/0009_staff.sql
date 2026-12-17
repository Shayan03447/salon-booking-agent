-- 0009: staff side: notifications to staff, one-time action links, and the audit trail.
-- FRD §10.7, §6.15 (FR-STF-01..06), §6.11 (FR-DEP-04).

-- Outbox for staff messages (FR-STF-01). Written first, then delivered by the channel.
-- For channel 'panel' (simulator), the row showing in the staff pane IS the delivery.
CREATE TABLE staff_notifications (
  id               bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  tenant_id        text NOT NULL REFERENCES tenants (tenant_id),
  conversation_id  bigint,          -- empty for the daily digest
  type             text NOT NULL
                   CHECK (type IN ('handoff', 'deposit_proof', 'wrote_again', 'window_expired',
                                   'dead_batch', 'reminder', 'daily_digest')),
  channel          text NOT NULL
                   CHECK (channel IN ('panel', 'telegram', 'whatsapp', 'email')),
  payload          jsonb NOT NULL CHECK (jsonb_typeof(payload) = 'object'),
  status           text NOT NULL DEFAULT 'pending'
                   CHECK (status IN ('pending', 'sent', 'failed')),
  attempts         integer NOT NULL DEFAULT 0 CHECK (attempts >= 0),
  next_attempt_at  timestamptz NOT NULL DEFAULT now(),
  last_error       text,
  created_at       timestamptz NOT NULL DEFAULT now(),
  sent_at          timestamptz,
  FOREIGN KEY (tenant_id, conversation_id) REFERENCES conversations (tenant_id, conversation_id),
  CONSTRAINT staff_notifications_sent_needs_time
    CHECK (status <> 'sent' OR sent_at IS NOT NULL)
);
CREATE INDEX staff_notifications_queue  ON staff_notifications (status, next_attempt_at);
CREATE INDEX staff_notifications_tenant ON staff_notifications (tenant_id, created_at);

-- One-time staff links: Approve / Reject deposit, Resume bot (FR-STF-03, FR-STF-04).
-- Only the SHA-256 of the token is stored. A leaked database cannot be used to click links.
CREATE TABLE staff_actions (
  token_hash   text PRIMARY KEY CHECK (token_hash ~ '^[0-9a-f]{64}$'),
  tenant_id    text NOT NULL REFERENCES tenants (tenant_id),
  action       text NOT NULL
               CHECK (action IN ('approve_deposit', 'reject_deposit', 'resume_bot',
                                 'mark_completed', 'mark_no_show')),
  target_type  text NOT NULL CHECK (target_type IN ('booking', 'conversation')),
  target_id    bigint NOT NULL,
  created_at   timestamptz NOT NULL DEFAULT now(),
  expires_at   timestamptz NOT NULL,   -- created_at + 72 h
  used_at      timestamptz,            -- set once; a used link never works again
  -- Each action points at the right kind of record.
  CONSTRAINT staff_actions_target_matches
    CHECK ((action = 'resume_bot' AND target_type = 'conversation')
           OR (action <> 'resume_bot' AND target_type = 'booking')),
  CONSTRAINT staff_actions_expires_after_created
    CHECK (expires_at > created_at)
);

-- Who changed what, when, before and after (FR-STF-05, FR-CNV-04).
-- Rows are only ever added. Write-protection by database role comes at Level B.
CREATE TABLE audit_log (
  id          bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  at          timestamptz NOT NULL DEFAULT now(),
  actor_type  text NOT NULL CHECK (actor_type IN ('system', 'staff', 'operator', 'customer')),
  actor_id    text,                   -- e.g. the staff link's token_hash
  tenant_id   text REFERENCES tenants (tenant_id),
  entity      text NOT NULL,          -- e.g. 'booking', 'conversation'
  entity_id   text NOT NULL,
  action      text NOT NULL,          -- e.g. 'approve_deposit'
  before      jsonb,
  after       jsonb
);
CREATE INDEX audit_log_entity ON audit_log (entity, entity_id, at);
CREATE INDEX audit_log_tenant ON audit_log (tenant_id, at);