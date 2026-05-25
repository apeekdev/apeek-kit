# Cross-Feature Audit: [FEATURES]

**Generated**: [TIMESTAMP]
**Scope**: [FEATURE_LIST]
**Strategy**: [DIRECT | CLUSTERED | PHASED]
**Branch**: [BRANCH]

---

<!-- CLUSTERED/PHASED only: include this section. Remove for DIRECT. -->
## Clustering

**Targets**: [TARGET_COUNT] features → [CLUSTER_COUNT] clusters

| Cluster | Features | Shared Entities | Edge Type |
|---------|----------|-----------------|-----------|
| [cluster-name] | NNN, NNN | [Entity, Entity] | [dependency / shared-entity / shared-file] |

<!-- End CLUSTERED/PHASED section -->

---

## Dependency Graph

[Describe cross-feature dependencies as text or mermaid diagram]

```
Feature A ──FK──→ Feature B
Feature B ──FK──→ Feature C
Feature A ──shared service──→ Feature C
```

---

## Shared Entities

| Entity | Features | Role in Each | Potential Conflicts |
|--------|----------|--------------|---------------------|

---

## Findings

### [FINDING-ID] — [Title]

**Type**: CONFLICT | OVERLAP | DRIFT | DEPENDENCY | CONTRACT_DRIFT | CONTRACT_MISSING
**Severity**: CRITICAL | HIGH | MEDIUM | LOW
**Features**: [NNN-name], [NNN-name]

**Evidence**:
```
file:line — exact code quote
file:line — exact code quote
```

**Description**: [What the finding means and why it matters]

**Impact**: [What breaks or degrades if not addressed]

---

## Summary

| Type | Count | Critical | High | Medium | Low |
|------|-------|----------|------|--------|-----|
| CONFLICT | | | | | |
| OVERLAP | | | | | |
| DRIFT | | | | | |
| DEPENDENCY | | | | | |
| CONTRACT_DRIFT | | | | | |
| CONTRACT_MISSING | | | | | |
| **Total** | | | | | |

## Next Actions

- [ ] [Action item from findings]
