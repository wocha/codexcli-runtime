# Runtime notes

An `apply_patch`/devpts/sandbox failure was observed with the strict-ish first
wrapper. The default runtime is intentionally less restrictive and does not use
`--cap-drop=ALL` or `--security-opt no-new-privileges`. The strict wrapper is
retained to compare whether those settings cause the apply_patch/devpts issue.

## PDF source extraction

PDF migration workflows must extract text from the actual source PDFs. If
`pdftotext` is unavailable, or extraction is empty or unusable, Codex must stop
rather than reconstructing content from memory.
