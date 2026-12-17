-- 0006: the two "mailboxes" of the bot. FRD §10.4, §10.5.
--   inbound_events    = every event Meta (or the simulator) sends, stored exactly once.
--   outbound_messages = every reply waiting to be sent, sent exactly once (outbox).

CREATE TABLE inbound_events (
  id              bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  message_id      text NOT NULL UNIQUE,          -- Meta's id: the same event twice is stored once
  page_id         text,                          -- which page/IG account it was sent to
  tenant_id       text REFERENCES tenants (tenant_id),
  conversation_id bigint,
  kind            text NOT NULL
                  CHECK (kind IN ('text', 'image', 'attachment_other', 'postback',
                                  'referral', 'staff_echo', 'unknown')),
  text            text,
  attachments     jsonb,
  ad_id           text,
  ad_ref          text,
  ad_source       text,
  meta_ts         timestamptz,                   -- when the customer sent it (Meta's time)
  received_at     timestamptz NOT NULL DEFAULT now(),

  -- Work-queue fields (FRD §6.5, §7.3)
  status          text NOT NULL DEFAULT 'pending'
                  CHECK (status IN ('pending', 'processing', 'done', 'ignored', 'dead')),
  status_reason   text,
  attempts        integer NOT NULL DEFAULT 0 CHECK (attempts >= 0),
  next_attempt_at timestamptz NOT NULL DEFAULT now(),
  last_error      text,
  batch_id        uuid,

  -- The conversation must belong to the SAME salon.
  FOREIGN KEY (tenant_id, conversation_id) REFERENCES conversations (tenant_id, conversation_id),
  -- Only ignored events (e.g. unknown page, FR-TEN-02) may lack a salon/conversation.
  CONSTRAINT inbound_needs_owner
    CHECK (status = 'ignored' OR (tenant_id IS NOT NULL AND conversation_id IS NOT NULL))
);

CREATE INDEX inbound_events_queue ON inbound_events (status, next_attempt_at);
CREATE INDEX inbound_events_conversation ON inbound_events (conversation_id, meta_ts);


CREATE TABLE outbound_messages (
  id              bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  tenant_id       text NOT NULL REFERENCES tenants (tenant_id),
  conversation_id bigint NOT NULL,
  dedupe_key      text NOT NULL UNIQUE,          -- same key twice = same message: sent once
  kind            text NOT NULL
                  CHECK (kind IN ('reply', 'card_reserved', 'card_confirmed', 'template', 'fallback')),
  text            text NOT NULL CHECK (btrim(text) <> ''),

  -- Work-queue fields (FRD §6.13, §7.3)
  status          text NOT NULL DEFAULT 'pending'
                  CHECK (status IN ('pending', 'sending', 'sent', 'sent_dry_run',
                                    'failed', 'expired_window', 'dead')),
  attempts        integer NOT NULL DEFAULT 0 CHECK (attempts >= 0),
  next_attempt_at timestamptz NOT NULL DEFAULT now(),
  last_error      text,
  meta_message_id text,

  -- Tracing: which batch / AI run / prompt produced it (FRD §8.1, §14)
  batch_id        uuid,
  correlation_id  text,
  prompt_version  text,
  model           text,

  created_at      timestamptz NOT NULL DEFAULT now(),
  sent_at         timestamptz,

  FOREIGN KEY (tenant_id, conversation_id) REFERENCES conversations (tenant_id, conversation_id),
  -- A message marked sent must say when.
  CONSTRAINT outbound_sent_needs_time
    CHECK (status NOT IN ('sent', 'sent_dry_run') OR sent_at IS NOT NULL)
);

CREATE INDEX outbound_messages_queue ON outbound_messages (status, next_attempt_at);
CREATE INDEX outbound_messages_conversation ON outbound_messages (conversation_id, created_at);