-- 0007: bookings, with the database itself forbidding double booking.
-- FRD §10.6, §6.10 (booking), §6.11 (deposit), Appendix B (states).

-- A booking must use a chair at the SAME location it names.
-- (Changing an earlier table in a NEW migration: 0004 is never edited.)
ALTER TABLE resources
  ADD CONSTRAINT resources_resource_location_uq UNIQUE (resource_id, location_id);

CREATE TABLE bookings (
  booking_id           bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  tenant_id            text NOT NULL REFERENCES tenants (tenant_id),
  conversation_id      bigint NOT NULL,
  service_id           bigint NOT NULL,
  location_id          bigint NOT NULL,
  resource_id          bigint NOT NULL,

  -- Start and end in UTC. '[)' = start included, end excluded,
  -- so 2:00-5:00 and 5:00-7:00 do not overlap.
  during               tstzrange NOT NULL
                       CHECK (lower(during) IS NOT NULL AND upper(during) IS NOT NULL
                              AND lower(during) < upper(during)
                              AND lower_inc(during) AND NOT upper_inc(during)),

  status               text NOT NULL DEFAULT 'reserved'
                       CHECK (status IN ('reserved', 'confirmed', 'expired', 'cancelled',
                                         'completed', 'no_show')),

  -- Snapshots: later price changes do not change an existing booking.
  price_cents          integer NOT NULL CHECK (price_cents >= 0),
  deposit_amount_cents integer NOT NULL CHECK (deposit_amount_cents >= 0),

  deposit_status       text NOT NULL DEFAULT 'requested'
                       CHECK (deposit_status IN ('requested', 'proof_received', 'verified',
                                                 'rejected', 'waived')),
  deposit_proof        jsonb,          -- image URLs of the payment screenshot
  hold_expires_at      timestamptz,    -- unpaid reservation ends here (FR-BKG-06)
  verified_by          text,           -- which staff member decided (FR-DEP-04)
  verified_at          timestamptz,

  created_at           timestamptz NOT NULL DEFAULT now(),
  updated_at           timestamptz NOT NULL DEFAULT now(),

  -- Everything must belong to the SAME salon.
  FOREIGN KEY (tenant_id, conversation_id) REFERENCES conversations (tenant_id, conversation_id),
  FOREIGN KEY (tenant_id, service_id)      REFERENCES services (tenant_id, service_id),
  FOREIGN KEY (tenant_id, resource_id)     REFERENCES resources (tenant_id, resource_id),
  FOREIGN KEY (resource_id, location_id)   REFERENCES resources (resource_id, location_id),

  -- THE rule: one chair cannot have two active bookings at overlapping times (FR-BKG-04).
  CONSTRAINT bookings_no_double_booking
    EXCLUDE USING gist (resource_id WITH =, during WITH &&)
    WHERE (status IN ('reserved', 'confirmed')),

  -- Confirmed only after the deposit is verified or waived by staff (FR-DEP-05).
  CONSTRAINT bookings_confirmed_needs_deposit
    CHECK (status <> 'confirmed' OR deposit_status IN ('verified', 'waived')),
  -- A staff decision records who and when (FR-DEP-04).
  CONSTRAINT bookings_staff_decision_recorded
    CHECK (deposit_status NOT IN ('verified', 'rejected', 'waived')
           OR (verified_by IS NOT NULL AND verified_at IS NOT NULL)),
  -- A reservation always has an end to its hold (FR-BKG-06).
  CONSTRAINT bookings_reserved_needs_hold
    CHECK (status <> 'reserved' OR hold_expires_at IS NOT NULL),
  -- "Proof received" means there is proof.
  CONSTRAINT bookings_proof_needs_image
    CHECK (deposit_status <> 'proof_received' OR deposit_proof IS NOT NULL)
);

-- At most one active booking per conversation (FR-BKG-07).
CREATE UNIQUE INDEX bookings_one_active_per_conversation
  ON bookings (conversation_id) WHERE status IN ('reserved', 'confirmed');

-- Fast lookup for the job that expires unpaid holds (FR-BKG-06).
CREATE INDEX bookings_hold_sweep
  ON bookings (hold_expires_at) WHERE status = 'reserved' AND deposit_status = 'requested';

CREATE TRIGGER bookings_set_updated_at
  BEFORE UPDATE ON bookings
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();