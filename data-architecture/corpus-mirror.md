# Corpus mirror — one vector store, provenance preserved

Mad Hare centralizes its **agent corpus** (the thing Conflux retrieves
from) in `mh_conflux.corpus`. Source content lives in `mh_docs` and
`mh_sites`; the corpus is **mirrored** from those content databases by an
audit-event-driven worker.

## The principle

- **One vector store.** Agents query one place, not N content databases.
- **Provenance preserved.** Every corpus row points back to the specific
  source row + version it was derived from.
- **Mirror-on-publish.** A publish in `mh_docs` or `mh_sites` writes an
  `audit.events` row. The mirror worker consumes that event and produces
  the corpus row, chunks, and embeddings.
- **mh_conflux does not own content.** It owns operational + agentic
  state. Content lives in the content databases; the corpus is a
  read-optimized projection.

## The flow

```
mh_docs.content.document_versions          (immutable body publish)
  ↓
mh_docs.audit.events                       (action = 'document_version.published')
  ↓                                        ← LISTEN/NOTIFY or polling
mh-api · corpus mirror worker              (inside mh-api process)
  ↓
mh_conflux.corpus.mirror_jobs              (job tracker)
  ↓
mh_conflux.corpus.documents                (one row per source version)
  ↓
mh_conflux.corpus.document_chunks          (one row per chunk)
  ↓
mh_conflux.corpus.document_embeddings      (one row per chunk × embedding model)
```

## Provenance columns on every corpus row

```
source_db          'mh_docs' | 'mh_sites' | 'external'
source_schema      'content' | ...
source_table       'documents' | 'pages' | 'page_versions'
source_row_id      → the source primary key
source_version_id  → the specific immutable version snapshot
content_hash       → matches the source for drift detection
```

The agent's retrieval response includes those columns. The UI links a
retrieved chunk back to its source row in `mh_docs` for review.

## Drift detection

The `content_hash` lets the worker detect drift cheaply:

- On every mirror run, the worker checks the source's current
  `content_hash` against the corpus row.
- If they differ, the corpus row is **superseded** (status =
  `superseded`), a new corpus row + chunks + embeddings are produced from
  the current source, and a `mirror_jobs.action = 'rehydrate'` event is
  written.
- The agent stops returning superseded rows in new queries.

## Why "centralized in mh_conflux" instead of per-source-DB indexes

Three reasons:

1. **One pgvector index** with one HNSW build configuration is cheaper
   to operate than N indexes.
2. **Cross-source retrieval works without joins.** When the agent needs
   to retrieve across `mh_docs` and `mh_sites` content, it runs one
   query.
3. **Source databases stay focused on their CMS shape.** They don't
   grow vector columns and HNSW indexes that bloat the OLTP working set.

## What this gets us

- Provenance: every retrieval result is traceable back to a specific
  source version.
- Drift safety: a publish in `mh_docs` cascades to a corpus update; a
  manual edit that bypasses publish gets caught by content hash check.
- Future-proof: when retrieval outgrows pgvector (tens of millions of
  embeddings, p99 latency that caching can't rescue), only the corpus
  database moves to AlloyDB. The content databases stay on Cloud SQL.
