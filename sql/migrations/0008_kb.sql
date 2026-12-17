-- 0008: kb = knowledge-base chunks the bot searches (RAG): FAQs, policies, aftercare.
-- Prices are NEVER taken from here (FR-PRI-01). They come only from services.
-- FRD §10.7, §6.9 (FR-PRI-04..07).

CREATE TABLE kb (
  id           bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  tenant_id    text NOT NULL REFERENCES tenants (tenant_id),
  topic        text NOT NULL CHECK (btrim(topic) <> ''),
  content      text NOT NULL CHECK (btrim(content) <> ''),
  metadata     jsonb NOT NULL CHECK (jsonb_typeof(metadata) = 'object'),

  -- 1536 numbers = the size text-embedding-3-small produces (EMBED_MODEL).
  -- A vector of any other size is refused.
  embedding    vector(1536) NOT NULL,
  -- Which model made this vector. Lets a health check catch a model mix-up (FR-PRI-06).
  embed_model  text NOT NULL,

  created_at   timestamptz NOT NULL DEFAULT now(),

  -- n8n's vector-store node filters on metadata->>'tenant_id', our SQL on the
  -- tenant_id column. Both must say the same salon (FR-PRI-07).
  -- "IS NOT NULL" matters: a CHECK that evaluates to NULL counts as passed.
  CONSTRAINT kb_metadata_tenant_matches
    CHECK (metadata->>'tenant_id' IS NOT NULL AND metadata->>'tenant_id' = tenant_id)
);

-- Every search starts with "only this salon".
CREATE INDEX kb_tenant ON kb (tenant_id);

-- No vector index (HNSW) yet: a few hundred chunks per salon are read in full,
-- which is exact. Add one in a later migration when the KB grows.