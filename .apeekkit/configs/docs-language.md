# Documentation Language Policy

Language policy for separating English source files from English output documentation.

## Output Language

All **produced project documentation** (new files you create or updates you write into markdown docs) **MUST** be written in **English**.

## Source Artifacts (English)

Source operational artifacts **MUST** remain in **English**:

- `.claude/commands/**`
- `.apeekkit/templates/**`
- `.apeekkit/configs/**`
- `.apeekkit/scripts/**`

Use these English sources as inputs, but when generating actual output documents, write them in English.

## Target Artifacts (English)

Target documentation **MUST** be written in English:

- `.apeekkit/memory/constitution.md`
- `specs/**`

## Translation Rules

- Do **NOT** translate product/service names, technology names, library/framework names, acronyms, or other proper technical terms — keep their original spelling (typically English).
- Code identifiers, CLI commands, file paths, and configuration keys remain as-is.
- Section headings in specs follow the template structure but use English text.
