# Governance & Technical Decision-Making

These principles guide all technical decisions and implementation choices:

- **Principle Priority:** When principles conflict, priority order is: Security > Data Integrity > Performance > UX Consistency > Code Quality > Convenience.
- **ADR (Architecture Decision Records):** All significant technical decisions (new dependency, architecture change, pattern deviation) MUST be documented as ADR in `specs/` or `docs/adr/`.
- **Deviation Process:** Any deviation from constitution principles MUST be:
  1. Documented with rationale.
  2. Approved by tech lead or through team review.
  3. Time-boxed with a remediation plan (technical debt ticket created).
- **Compliance Verification:** `/apeekkit.verify` MUST check adherence to constitution principles for critical and high-risk tasks.