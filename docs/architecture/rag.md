# RAG job-fit matcher

The pipeline behind `POST /api/job_match` and the `match_job` tool.

- **RAG job-fit matcher** (study guide: [docs/RAG.md](../RAG.md)): a job description goes to
  `MatchJobUseCase`. It embeds the text with OpenAI (`text-embedding-3-small` at 1024 dimensions), takes the 8 nearest `KnowledgeChunk`s by cosine distance
  (`neighbor` gem), at most 2 per source title so one README can't fill the prompt, and sends them to `gpt-6-luna` (`OpenaiClient`, Responses API, plain REST) as numbered
  documents. There are no native citations for passed-in text, so a strict `RESPONSE_SCHEMA` forces a JSON reply of paragraphs
  with the document numbers behind each. Out-of-range numbers are dropped, and the rest map to a
  deduped source list. Only MCP gets the citations and sources: `POST /api/job_match` returns just the
  joined `summary` string, which is all the page shows. Refusals and content-filter stops raise
  `ArgumentError` (a 422); any other non-`completed` status raises `OpenaiClient::Error` (a 500). The corpus is built
  offline, by hand (`bin/rails knowledge:ingest`; there's no scheduled job), by `IngestKnowledgeUseCase` from `profile.yml` (en) and the READMEs in
  `config/knowledge.yml`. It's idempotent: a chunk is keyed by the SHA-256 of its source type, title, url and
  content (not `source_ref`, which shifts with position), so only changed chunks are re-embedded and chunks nothing produces any more are deleted. A README 404
  counts as "gone", but any other GitHub failure raises, so an outage can't wipe a repo's chunks.
  The Stimulus controller writes model output with `textContent` only, never `innerHTML`.
  `rescue_from` handlers run outside `switch_locale`, so `Api::FormController#localized`
  translates them via `request_locale`.
