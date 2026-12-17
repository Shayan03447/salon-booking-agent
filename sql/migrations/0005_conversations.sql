-- 0005: conversations = one row per customer, per salon, per platform.
-- Holds who the customer is, where the chat stands, and the processing lock.
-- FRD §10.3, §6.6 (state/stage), §6.12 (handoff), FR-ADS-01 (first ad).

CREATE TABLE conversations (
  conversation_id         bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  tenant_id               text NOT NULL REFERENCES tenants (tenant_id),
  platform                text NOT NULL CHECK (platform IN ('messenger', 'instagram')),
  psid                    text NOT NULL CHECK (btrim(psid) <> ''),   -- the customer's id from Meta

  -- Who answers: the bot, a human, or nobody (abuse). FR-CNV-02
  state                   text NOT NULL DEFAULT 'bot'
                          CHECK (state IN ('bot', 'human', 'blocked')),
  -- How far the sale got. Only code changes it. FR-CNV-03
  stage                   text NOT NULL DEFAULT 'new'
                          CHECK (stage IN ('new', 'quoted', 'details_collected', 'reserved',
                                           'confirmed', 'completed', 'lost')),

  -- Customer details (FR-CNV-04)
  name                    text,
  phone_e164              text CHECK (phone_e164 ~ '^\+[1-9][0-9]{6,14}$'),
  email                   text CHECK (email ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$'),
  style_interest          text,
  preferred_location_id   bigint,
  language                text,

  -- Which ad brought the customer (FR-ADS-01)
  first_ad_id             text,
  first_ad_ref            text,
  first_ad_source         text,

  last_inbound_at         timestamptz,
  last_outbound_at        timestamptz,

  -- Processing lock: one worker per conversation at a time (FRD §6.5)
  locked_until            timestamptz,
  lock_owner              text,

  -- Handoff to a human (FR-HND-02)
  handoff_reason          text,
  handoff_category        text,
  handoff_at              timestamptz,
  unsupported_notified_at timestamptz,

  created_at              timestamptz NOT NULL DEFAULT now(),
  updated_at              timestamptz NOT NULL DEFAULT now(),

  UNIQUE (tenant_id, platform, psid),
  UNIQUE (tenant_id, conversation_id),     -- lets other tables check "same salon"
  FOREIGN KEY (tenant_id, preferred_location_id) REFERENCES locations (tenant_id, location_id),
  CONSTRAINT conversations_human_needs_reason
    CHECK (state <> 'human' OR (handoff_reason IS NOT NULL AND handoff_at IS NOT NULL))
);

-- Database-enforced rules for updates:
--   FR-ADS-01: the first ad that brought the customer is never overwritten.
--   FR-CNV-04: stored customer details are never replaced by empty values.
CREATE FUNCTION conversations_protect_fields() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF OLD.first_ad_id     IS NOT NULL THEN NEW.first_ad_id     := OLD.first_ad_id;     END IF;
  IF OLD.first_ad_ref    IS NOT NULL THEN NEW.first_ad_ref    := OLD.first_ad_ref;    END IF;
  IF OLD.first_ad_source IS NOT NULL THEN NEW.first_ad_source := OLD.first_ad_source; END IF;

  IF NULLIF(btrim(NEW.name), '')           IS NULL THEN NEW.name           := OLD.name;           END IF;
  IF NULLIF(btrim(NEW.phone_e164), '')     IS NULL THEN NEW.phone_e164     := OLD.phone_e164;     END IF;
  IF NULLIF(btrim(NEW.email), '')          IS NULL THEN NEW.email          := OLD.email;          END IF;
  IF NULLIF(btrim(NEW.style_interest), '') IS NULL THEN NEW.style_interest := OLD.style_interest; END IF;
  IF NULLIF(btrim(NEW.language), '')       IS NULL THEN NEW.language       := OLD.language;       END IF;
  IF NEW.preferred_location_id IS NULL THEN NEW.preferred_location_id := OLD.preferred_location_id; END IF;
  RETURN NEW;
END $$;

CREATE TRIGGER conversations_protect_fields
  BEFORE UPDATE ON conversations
  FOR EACH ROW EXECUTE FUNCTION conversations_protect_fields();

CREATE TRIGGER conversations_set_updated_at
  BEFORE UPDATE ON conversations
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();