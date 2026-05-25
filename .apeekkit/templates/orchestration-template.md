# Orchestration Journal: [FEATURE_NAME]

**Feature**: `[FEATURE_ID]`
**Branch**: `[BRANCH_NAME]`
**Started**: [ISO8601_TIMESTAMP]
**Route**: [BACKEND_ONLY | UI_NO_FIGMA | UI_WITH_FIGMA]

## Pipeline Progress

- [ ] PHASE_SPECIFY → apeekkit.specify
- [ ] PHASE_FLOW_ANALYSIS → apeekkit.flow-analysis *(skip if --lite or --no-flow-analysis)*
- [ ] PHASE_PLAN → apeekkit.plan
- [ ] PHASE_UI → apeekkit.ui-plan / apeekkit.ui *(optional, UI routes only)*
- [ ] PHASE_TASKS → apeekkit.tasks
- [ ] PHASE_TASKS_REVIEW → apeekkit.tasks-review *(skip if --lite or --no-review)*
- [ ] PHASE_IMPLEMENT → apeekkit.implement
- [ ] PHASE_IMPLEMENT_UI → apeekkit.implement-ui *(optional, UI routes only)*
- [ ] PHASE_VERIFY → apeekkit.verify
- [ ] PHASE_VERIFY_UI → apeekkit.verify-ui *(optional, UI routes only)*
- [ ] PHASE_AUDIT → apeekkit.audit-spec *(skip if --lite or --no-audit)*
- [ ] PHASE_FIX → apeekkit.fix *(if issues found)*
- [ ] PHASE_DONE
- [ ] PHASE_FOLLOWUP → audit, verify-orchestration, doc sync, GitHub *(optional, user-selected)*

## Step Log

*(Entries appended automatically by orchestrator)*

## Notes

*(Manual observations or decisions)*

<!-- ORCHESTRATION_STATE
{
  "version": 1,
  "featureId": "[FEATURE_ID]",
  "apeekKitVersion": "[APEEK_KIT_SHA]",
  "commandHashes": {},
  "route": "[ROUTE]",
  "currentPhase": "PHASE_SPECIFY",
  "completedSteps": [],
  "skippedPhases": [],
  "failCount": {
    "fix": 0,
    "retries": {}
  },
  "issueCount": {
    "current": null,
    "previous": null
  },
  "filesChanged": [],
  "accumulatedContext": {
    "decisions": [],
    "constraints": "",
    "interfaces": ""
  },
  "metrics": {
    "enabled": false,
    "phases": {},
    "totals": {
      "durationSec": 0,
      "contextPromptChars": 0,
      "responseChars": 0,
      "phaseCount": 0,
      "fixIterations": 0
    }
  },
  "startedAt": "[ISO8601_TIMESTAMP]",
  "updatedAt": "[ISO8601_TIMESTAMP]"
}
-->
