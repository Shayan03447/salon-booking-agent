-- 0004: where a salon works (locations), what gets booked (resources),
-- and what it sells (services = the ONLY source of prices). FRD §10.2, FR-PRI-01.

-- A salon can have several studios (branches).
CREATE TABLE locations (
  location_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  tenant_id   text NOT NULL REFERENCES tenants (tenant_id),
  label       text NOT NULL CHECK (btrim(label) <> ''),
  address     text,
  active      boolean NOT NULL DEFAULT true,
  UNIQUE (tenant_id, label),
  UNIQUE (tenant_id, location_id)   -- lets other tables check "same salon"
);

-- A bookable seat/braider inside a location. Double booking is checked per resource.
CREATE TABLE resources (
  resource_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  tenant_id   text NOT NULL,
  location_id bigint NOT NULL,
  label       text NOT NULL CHECK (btrim(label) <> ''),
  active      boolean NOT NULL DEFAULT true,
  UNIQUE (location_id, label),
  UNIQUE (tenant_id, resource_id),
  -- The location must belong to the SAME salon (no mixing salons).
  FOREIGN KEY (tenant_id, location_id) REFERENCES locations (tenant_id, location_id)
);

-- The price list. price_cents NULL = price unknown -> the bot escalates (FR-PRI-02).
CREATE TABLE services (
  service_id       bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  tenant_id        text NOT NULL REFERENCES tenants (tenant_id),
  name             text NOT NULL CHECK (btrim(name) <> ''),
  aliases          text[] NOT NULL DEFAULT '{}',
  category         text,
  price_cents      integer CHECK (price_cents >= 0),
  price_note       text,
  hair_included    boolean,
  duration_minutes integer CHECK (duration_minutes > 0),
  active           boolean NOT NULL DEFAULT true,
  source           text,
  created_at       timestamptz NOT NULL DEFAULT now(),
  updated_at       timestamptz NOT NULL DEFAULT now(),
  UNIQUE (tenant_id, service_id)
);

-- One name once per salon ("Knotless Braids" can exist in two salons, not twice in one).
CREATE UNIQUE INDEX services_tenant_name_uq ON services (tenant_id, lower(name));

-- Fast fuzzy search on names: "knotles braid" -> "Knotless Braids" (needs pg_trgm, 0001).
CREATE INDEX services_name_trgm ON services USING gin (lower(name) gin_trgm_ops);

CREATE TRIGGER services_set_updated_at
  BEFORE UPDATE ON services
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();