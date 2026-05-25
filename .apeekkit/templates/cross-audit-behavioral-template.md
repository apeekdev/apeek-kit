# Behavioral Cross-Feature Audit: [FEATURES]

**Generated**: [TIMESTAMP]
**Scope**: [FEATURE_LIST]
**Strategy**: [DIRECT | SCENARIO-CLUSTERED | SCENARIO-PHASED]
**Branch**: [BRANCH]
**Mode**: behavioral

---

<!-- SCENARIO-CLUSTERED/PHASED only: include this section. Remove for DIRECT. -->
## Scenario Clusters

**Targets**: [TARGET_COUNT] features → [CLUSTER_COUNT] scenario clusters

| Scenario | Features | Triggering Actions |
|----------|----------|--------------------|
| [scenario-name] | NNN, NNN, NNN | [action1, action2] |

### Action × Domain Matrix

| User Action | Features Affected |
|-------------|-------------------|
| [action] | NNN, NNN, NNN |

<!-- End SCENARIO-CLUSTERED/PHASED section -->

---

## Behavioral Model

### Feature [NNN] — [name]

**User Journeys**:
- US[N]: [user story summary]
  - Journey: [step1] → [step2] → [step3]
  - Preconditions: [what must exist]
  - Postconditions: [what changes]
  - Actor: [DM | player | all]

**Business Rules**:
- BR[N]: [rule description]
  - Scope: [what entities/actions it covers]
  - Invariant: [condition that must hold]

**Permissions**:
- [action] → [role constraint]

**UI Ownership**:
- [ui-slot] → [exclusive|shared] ([component]) — [desktop|mobile|both]

**State Assumptions**:
- Assumes: [what state from other features is expected]
- Modifies: [what state this feature changes]
- Persists: [what MUST be saved to DB]

**Domain Mechanics References**:
- [mechanic name] — [defined here | referenced only | undefined]

---

## Pass A: Pairwise Findings

### [BF-NNN] — [Title]

**Type**: CONFLICT | DEPENDENCY | DRIFT | OVERLAP
**Severity**: CRITICAL | HIGH | MEDIUM | LOW
**Features**: [NNN-name], [NNN-name]

**Spec Evidence**:
> spec.md Feature [NNN], [FR/US ref]: "[exact quote]"
> spec.md Feature [NNN], [FR/US ref]: "[exact quote]"

**Code Evidence** (if implemented):
```
file:line — exact code quote
```

**Contradiction**: [What exactly conflicts and why]
**User Impact**: [What the user sees or experiences]
**Resolution Options**:
1. [Option A]
2. [Option B]

---

## Pass B: Data Visibility & Security

### [DL-NNN] — [Title]

**Type**: DATA_LEAK
**Severity**: CRITICAL | HIGH | MEDIUM | LOW
**Features**: [NNN-name], [NNN-name]

**Data Flow**:
- Entity: [what data]
- Initial sync: [how it's sent on connect — filtered? unfiltered?]
- Real-time broadcast: [how updates are sent — filtered? unfiltered?]
- Inconsistency: [what differs between initial sync and broadcast]

**Spec Evidence**:
> [exact quote from spec defining visibility/privacy]

**Code Evidence**:
```
file:line — filtering code (or lack thereof)
file:line — broadcast code (or lack thereof)
```

**User Impact**: [What unauthorized data the user sees]
**Resolution Options**:
1. [Option A]
2. [Option B]

---

## Pass C: End-to-End User Journeys

### Journey [N]: [Journey Name]

**Steps**: [feature] step1 → [feature] step2 → [feature] step3 → ...
**Features touched**: [NNN], [NNN], [NNN]

#### Gaps Found

### [JB-NNN] — [Title]

**Type**: JOURNEY_BREAK
**Severity**: CRITICAL | HIGH | MEDIUM | LOW
**Gap at**: [which step/handoff is broken]

**Spec Evidence**:
> [exact quotes showing the gap]

**Code Evidence**:
```
file:line — code showing the gap (or missing code)
```

**User Impact**: [What the user experiences at this break point]
**Resolution Options**:
1. [Option A]
2. [Option B]

---

## Pass D: Domain Mechanics Completeness

### [DG-NNN] — [Title]

**Type**: DOMAIN_GAP
**Severity**: CRITICAL | HIGH | MEDIUM | LOW
**Mechanic**: [domain concept name]
**Referenced in**: [NNN-name], [NNN-name]
**Defined in**: [NNN-name | NONE]

**Evidence**:
- Feature [NNN] references: "[exact quote]"
- Feature [NNN] references: "[exact quote]"
- Definition: [exists at file:line | MISSING]
- Emitter: [exists at file:line | MISSING]
- Consumer: [exists at file:line | MISSING]

**User Impact**: [What happens when this mechanic is triggered]
**Resolution Options**:
1. [Option A]
2. [Option B]

---

## Pass E: Scale & Limits

### [SG-NNN] — [Title]

**Type**: SCALE_GAP
**Severity**: CRITICAL | HIGH | MEDIUM | LOW
**Entity**: [what grows unbounded or has mismatched limits]

**Evidence**:
```
file:line — enforced limit (or absence of limit)
file:line — cleanup path (or absence of cleanup)
```

**Spec Reference**: [what spec says about limits/persistence]
**User Impact**: [What degrades or breaks at scale]
**Resolution Options**:
1. [Option A]
2. [Option B]

---

## QA Verification Log

- False positives removed: [N]
  - [FP-N]: [finding ID] — [why it was a false positive]
- Findings re-verified: [N]
- Findings merged: [N]
  - [finding A] + [finding B] → [reason]

---

## Summary

| Type | Count | Critical | High | Medium | Low |
|------|-------|----------|------|--------|-----|
| CONFLICT | | | | | |
| DEPENDENCY | | | | | |
| DRIFT | | | | | |
| OVERLAP | | | | | |
| DATA_LEAK | | | | | |
| JOURNEY_BREAK | | | | | |
| DOMAIN_GAP | | | | | |
| SCALE_GAP | | | | | |
| **Total** | | | | | |

## Next Actions

- [ ] [Action item from findings]
