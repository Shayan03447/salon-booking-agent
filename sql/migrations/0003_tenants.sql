-- 003: tenants = one row per salon (client)
-- Level B columns (Meta token, CRM sheet, Calendar, LLM budget) come in a later migration.

-- Shared helper: Keeps updated_at correct on every update(used by many tables).
CREATE OR REPLACE FUNCTION set_updated_at() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    NEW.updated_at := now();
    RETURN NEW;
END $$;

CREATE TABLE tenants(
    tenant_id                   text PRIMARY KEY
                                CHECK (tenant_id ~ '^[a-z0-9_-]+$'),
    salon_name                  text NOT NULL,
    active                      boolean NOT NULL DEFAULT true,
    dry_run                     boolean NOT NULL DEFAULT false,
    timezone                    text NOT NULL
                                CHECK (now() AT TIME ZONE timezone IS NOT NULL),
    languages                   text[] NOT NULL
                                CHECK (cardinality(languages) >=1),
    default_country             text NOT NULL
                                CHECK (default_country ~ '^[A-Z]{2}$'),
    page_id                     text UNIQUE,
    ig_id                       text UNIQUE,
    deposit_amount_cents         integer NOT NULL CHECK(deposit_amount_cents >= 0),
    deposit_methods             text NOT NULL,
    deposit_handle              text NOT NULL,
    confirmed_label             text NOT NULL DEFAULT 'confirmed',
    review_link                 text,
    website                     text,
    owner_contact               text,
    promos                      text,
    business_hours              jsonb NOT NULL
                                CHECK  (jsonb_typeof(business_hours) = 'object'
                                        AND business_hours ?& ARRAY['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun']),
    hold_hours                  integer NOT NULL DEFAULT 12 CHECK (hold_hours > 0),
    min_lead_minutes            integer NOT NULL DEFAULT 60 CHECK (min_lead_minutes >= 0),
    booking_horizon_days        integer NOT NULL DEFAULT 60 CHECK (booking_horizon_days > 0),
    default_duration_minutes    integer CHECK (default_duration_minutes > 0),
    staff_notify_channel        text NOT NULL DEFAULT 'panel'
                                CHECK (staff_notify_channel IN ('panel', 'telegram','whatsapp', 'email')),
    staff_notify_target         text,
    kb_version                  text,
    created_at                  timestamptz NOT NULL DEFAULT now(),
    updated_at                  timestamptz NOT NULL DEFAULT now(),

    CONSTRAINT tenants_notify_target_needed
        CHECK (STAFF_NOTIFY_CHANNEL = 'panel' OR staff_notify_target IS NOT NULL),

    CONSTRAINT tenants_active_needs_channel
        CHECK (NOT active OR page_id IS NOT NULL OR ig_id IS NOT NULL)                
);
CREATE TRIGGER tenants_set_updated_at 
    BEFORE UPDATE ON tenants
    FOR EACH ROW EXECUTE FUNCTION set_updated_at();