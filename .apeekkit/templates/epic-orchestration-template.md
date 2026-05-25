# Epic Orchestration Journal: [FEATURE_NAME]

**Feature**: `[FEATURE_ID]`
**Branch**: `[BRANCH_NAME]`
**Started**: [ISO8601_TIMESTAMP]
**Mode**: epic
**Requested Specs**: [N | auto]

## Specs

| #   | Name        | Dir            | Status      |
| --- | ----------- | -------------- | ----------- |
| 1   | [spec-name] | phase-1-[slug] | not-started |
| 2   | [spec-name] | phase-2-[slug] | not-started |

## Epic Pipeline Progress

- [ ] PHASE_DECOMPOSE → apeekkit.decompose
- [ ] PHASE_RESEARCH_EPIC → apeekkit.research-epic (shared-research.md)
- [ ] PHASE_SPECIFY_ALL → apeekkit.specify × N (all specs before implementation)
- [ ] PHASE_SPEC_1 → orchestrate pipeline (phase-1-[slug])
- [ ] PHASE_INTEGRATE_1 → tsc + tests + cross-audit
- [ ] PHASE_SPEC_2 → orchestrate pipeline (phase-2-[slug])
- [ ] PHASE_INTEGRATE_2 → tsc + tests + cross-audit
- [ ] PHASE_EPIC_DONE
- [ ] PHASE_FOLLOWUP → audit, verify-orchestration, doc sync, GitHub _(optional, user-selected)_

## Step Log

_(Entries appended automatically by orchestrator)_

## Decisions

_(Architectural decisions recorded by PHASE_INTEGRATE cross-audit)_

## Integration Notes

_(Updated after each PHASE_INTEGRATE: what was implemented, which interfaces are closed)_

## Notes

_(Manual observations)_

<!-- ORCHESTRATION_STATE
{
  "version": 2,
  "mode": "epic",
  "featureId": "[FEATURE_ID]",
  "requestedSpecs": null,
  "interactiveMode": false,
  "epicPhase": "specify_all",
  "specifyCompleted": [],
  "researchEpicArtifact": null,
  "currentSpec": 0,
  "totalSpecs": 0,
  "specStates": [],  // each element: {"name": "...", "dir": "...", "status": "not-started", "commitSha": null}
  "integrationResults": [],
  "decisions": [],
  "failCount": {
    "fix": 0,
    "retries": {}
  },
  "metrics": {
    "enabled": false,
    "specs": {},
    "integration": {},
    "totals": {
      "durationSec": 0,
      "contextPromptChars": 0,
      "responseChars": 0,
      "phaseCount": 0,
      "fixIterations": 0,
      "specCount": 0
    }
  },
  "startedAt": "[ISO8601_TIMESTAMP]",
  "updatedAt": "[ISO8601_TIMESTAMP]"
}
-->
