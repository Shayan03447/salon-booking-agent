-- 0002: Remove the old tables from sql/01-schema.sql (old design).
-- All four were empty when this was written (checked 2026-12-03).
-- Replaced later by: tenants, kb, inbound_events, outbound_messages.
-- Safety lock: if any old table has data, stop and drop NOTHING.

DO $$
DECLARE
   t text;
   has_rows boolean;
BEGIN
   FOREACH T IN ARRAY ARRAY['kb', 'seen_messages', 'messages', 'tenants'] LOOP
    IF to_regclass(t) IS NOT NULL THEN
        EXECUTE format('SELECT EXISTS (SELECT 1 FROM %I)', t) INTO has_rows;
        IF has_rows THEN
            RAISE EXCEPTION 'Old table % still has data. Back it up first; nothing was dropped.',t;
        END IF;
    END IF;
    END LOOP;
END $$;

DROP TABLE IF EXISTS kb;
DROP TABLE IF EXISTS seen_messages;
DROP TABLE IF EXISTS messages;
DROP TABLE IF EXISTS tenants;

    