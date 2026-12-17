-- 0001: Postgres add-ons the app needs.
-- vector : KB embedding (similarity search)
-- pg_trgm: fuzzy matching of service names ("Knotles braid" -> "Knotless Braids")
-- btree_gist :lets booking use an EXCLUDE constraint (no double booking)

CREATE EXTENSION IF NOT EXISTS vector;
CREATE EXTENSION IF NOT EXISTS pg_trgm;
CREATE EXTENSION IF NOT EXISTS btree_gist;