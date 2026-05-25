# Verification Report: [FEATURE_NAME]

**Generated**: [TIMESTAMP]
**Feature**: [FEATURE_ID] — [FEATURE_NAME]
**Scope**: [SCOPE_DESCRIPTION]
**Duration**: [DURATION_SEC]s

---

## Summary

| Metric                 | Value               |
| ---------------------- | ------------------- |
| **Total Tasks**        | [TOTAL_TASKS]       |
| **Verified**           | [VERIFIED_COUNT] ✅ |
| **Issues Found**       | [ISSUES_COUNT] ⚠️   |
| **Skipped**            | [SKIPPED_COUNT] ⏭️  |
| **Overall Confidence** | [AVG_CONFIDENCE]%   |

### By Verification Level

| Level        | Tasks      | Passed      | Issues      | Avg Confidence   |
| ------------ | ---------- | ----------- | ----------- | ---------------- |
| L4 Deep      | [L4_TOTAL] | [L4_PASSED] | [L4_ISSUES] | [L4_CONFIDENCE]% |
| L2 Contract  | [L2_TOTAL] | [L2_PASSED] | [L2_ISSUES] | [L2_CONFIDENCE]% |
| L1 Structure | [L1_TOTAL] | [L1_PASSED] | [L1_ISSUES] | [L1_CONFIDENCE]% |
| L0 Existence | [L0_TOTAL] | [L0_PASSED] | [L0_ISSUES] | [L0_CONFIDENCE]% |

### By Risk Level

| Risk        | Tasks            | Issues            |
| ----------- | ---------------- | ----------------- |
| 🔴 Critical | [CRITICAL_TASKS] | [CRITICAL_ISSUES] |
| 🟠 High     | [HIGH_TASKS]     | [HIGH_ISSUES]     |
| 🟡 Medium   | [MEDIUM_TASKS]   | [MEDIUM_ISSUES]   |
| 🟢 Low      | [LOW_TASKS]      | [LOW_ISSUES]      |

### Adaptive Depth Breakdown

`L4 Deep: [L4_NEW_FILES] (new files) + [L4_CRITICAL] (critical) = [L4_TOTAL]. L2 + grep: [L2_GREP_COUNT]. Total coverage: [COVERAGE_PCT]%`

---

## FR Coverage Matrix

| FR      | Description      | Status                                                   | Reference        |
| ------- | ---------------- | -------------------------------------------------------- | ---------------- |
| [FR_ID] | [FR_DESCRIPTION] | [COVERED ✅ / NOT COVERED ❌ / CLARIFICATION_PENDING ⏳] | [TASK_ID or "—"] |

**FR Coverage: [COVERED_COUNT]/[TOTAL_FR] COVERED. [UNCOVERED_COUNT] NOT COVERED.**

---

## Automated Checks

### Domain-Specific Grep

<!--
  Populated automatically based on domain-specific grep from apeekkit.verify.
  If domain is not identified — section remains empty.
-->

**Domain**: [DOMAIN_TYPE or "Not identified"]
**Pattern**: [GREP_PATTERN or "—"]

| File        | Line       | Finding        | Classification                         | Reason   |
| ----------- | ---------- | -------------- | -------------------------------------- | -------- |
| [FILE_PATH] | [LINE_NUM] | [FINDING_TEXT] | [TRUE_POSITIVE ⚠️ / FALSE_POSITIVE ✅] | [REASON] |

**Total findings**: [TOTAL_FINDINGS] ([TRUE_POSITIVE_COUNT] true positive, [FALSE_POSITIVE_COUNT] false positive)

### Usage Verification

<!--
  Populated automatically for tasks with placement semantics.
  Checks that files are reachable from the entry point through ≤2 import levels.
-->

| Target File | Task      | Import Chain                     | Status                            |
| ----------- | --------- | -------------------------------- | --------------------------------- |
| [FILE_PATH] | [TASK_ID] | [CHAIN: file → importer → entry] | [REACHABLE ✅ / NOT REACHABLE ❌] |

---

## Behavioral Verification

<!--
  Behavioral verification runs by default. This section is ALWAYS present in the report.
  If behavioral passes were skipped (--no-behavioral), fill the table with "skipped" values
  and note: "Behavioral verification skipped (--no-behavioral flag)."
  Do NOT delete this section from the report.
-->

| Pass                  | Checked                      | Issues                                                                                                           |
| --------------------- | ---------------------------- | ---------------------------------------------------------------------------------------------------------------- |
| Journey Tracing       | [JOURNEY_COUNT] journeys     | [JOURNEY_GAPS] gap, [JOURNEY_INCOMPLETE] incomplete, [JOURNEY_NON_ATOMIC] non-atomic                             |
| Handler Consistency   | [HANDLER_COUNT] handlers     | [HANDLER_ISSUES] inconsistencies                                                                                 |
| Persistence Contracts | [PERSISTENCE_COUNT] entities | [PERSISTENCE_ISSUES] gaps                                                                                        |
| Security Lint         | [SECURITY_PATTERNS] patterns | [SECURITY_VISIBILITY] visibility leaks, [SECURITY_SANITIZATION] sanitization gaps, [SECURITY_INDEX] index issues |
| **Total behavioral**  | —                            | **[BEHAVIORAL_TOTAL]**                                                                                           |

### Journey Tracing Details

| US      | Journey               | Steps Traced                 | Gap               | Evidence           |
| ------- | --------------------- | ---------------------------- | ----------------- | ------------------ |
| [US_ID] | [JOURNEY_DESCRIPTION] | [STEPS_TRACED]/[STEPS_TOTAL] | [GAP_TYPE or "—"] | [FILE:LINE or "—"] |

### Handler Consistency Details

| Handler        | Auth            | Broadcast          | Dirty          | Validation | Filtering | Drift               |
| -------------- | --------------- | ------------------ | -------------- | ---------- | --------- | ------------------- |
| [HANDLER_NAME] | [REQUIRED_ROLE] | [BROADCAST_TARGET] | [DIRTY_MARKER] | [YES/NO]   | [YES/NO]  | [DRIFT_TYPE or "—"] |

### Persistence Contract Details

| Entity        | Schema  | Save Path | Load Path | Migration   | Status      |
| ------------- | ------- | --------- | --------- | ----------- | ----------- |
| [ENTITY_NAME] | [✅/❌] | [✅/❌]   | [✅/❌]   | [✅/❌/N/A] | [PASS/FAIL] |

### Security Lint Details

| Check        | Pattern           | File        | Issue         | Severity        |
| ------------ | ----------------- | ----------- | ------------- | --------------- |
| [CHECK_TYPE] | [PATTERN_MATCHED] | [FILE:LINE] | [DESCRIPTION] | [critical/high] |

---

## Issues Found

<!--
  Table is populated automatically based on detected issues.
  Full details — in issues.md
-->

| ID         | Task      | Type         | Severity         | File        | Status         |
| ---------- | --------- | ------------ | ---------------- | ----------- | -------------- |
| [ISSUE_ID] | [TASK_ID] | [ISSUE_TYPE] | [SEVERITY_BADGE] | [FILE_PATH] | [STATUS_BADGE] |

---

## Verified Tasks

<details>
<summary>Expand to see all [VERIFIED_COUNT] verified tasks</summary>

| Task      | Description        | Level   | Confidence    |
| --------- | ------------------ | ------- | ------------- |
| [TASK_ID] | [TASK_DESCRIPTION] | [LEVEL] | [CONFIDENCE]% |

</details>

---

## Next Actions

### Immediate (Issues to Fix)

<!--
  Auto-generated for issues with severity critical/high
-->

1. **[ISSUE_ID]**: [ISSUE_DESCRIPTION]
   - Command: `/apeekkit.fix --issue [ISSUE_ID]`
   - Estimated: [CAN_AUTO_FIX ? "Auto-fixable" : "Manual review needed"]

### Recommendations

<!--
  Additional recommendations based on analysis
-->

- [ ] [RECOMMENDATION_1]
- [ ] [RECOMMENDATION_2]

---

## Session Info

- **Agent**: apeekkit.verify
- **MCP Memory Latency**: [MCP_LATENCY_MS]ms
- **Cache Status**: [CACHE_HIT_MISS]
- **Log File**: `verification/verify.log`

---

_Report generated by `/apeekkit.verify`. See [issues.md](issues.md) for detailed issue information._
