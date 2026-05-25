# NOTICE

apeek-kit is a derivative work of [github/spec-kit](https://github.com/github/spec-kit),
licensed under the MIT License.

**Upstream:** Copyright GitHub, Inc.
**Forked from:** tag [`v0.2.0`](https://github.com/github/spec-kit/releases/tag/v0.2.0) (commit `5daaf23`) on 2025-03-09

The full upstream MIT License text is reproduced at the bottom of this file.

## Additions in apeek-kit

apeek-kit substantially extends the original scaffolding with functionality
not present in upstream, including:

- Modular verification pipeline (structural, behavioral, boundary, UI, visual)
- `fix` / `fix-visual` commands for closing the verify → fix loop
- Bash `--landing` pipeline with deterministic `plan-lite` / `tasks-lite`
  generators driven by Figma extraction
- Phase contracts framework (idempotency, font gates, asset usage ratios,
  section-regex single-source-of-truth)
- Modular composable constitution blocks
- Additional pipeline commands for intake, decomposition, orchestration,
  audit, cross-audit, UI specification, asset management, and GitHub issue export

See [README.md](README.md) for the full command list and pipeline documentation.

apeek-kit itself is licensed under the MIT License — see [LICENSE](LICENSE).
Copyright (c) 2026 Denis Bakanov, Apeek, and apeek-kit contributors.

---

## Upstream license (github/spec-kit)

```
MIT License

Copyright GitHub, Inc.

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```
