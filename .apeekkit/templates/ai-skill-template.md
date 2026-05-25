# AI Skill Specification: [SKILL_NAME]

**Skill ID**: `[kebab-case-id]`
**Created**: [DATE]
**Status**: Draft
**Depends on**: `docs/backlog/ai-skills.md` (skill framework architecture)

<!--
  This template defines the specification for a single AI Skill in the VTT assistant.
  A Skill = a managed, multi-step workflow that the AI assistant can execute.

  Architecture: Hybrid (C) — code controls the pipeline, LLM handles creative steps.
  Flow: Router detects intent → extractParams → plan → GM approves → execute.

  Reference: docs/backlog/ai-skills.md for framework types (SkillDefinition, SkillRuntime, etc.)
-->

## Overview

**Purpose**: [What this skill does in 1-2 sentences]
**Trigger**: [When should the router activate this skill — describe GM intent]
**Value**: [Why GM needs this as a skill vs. manual tool calls]

### Intent Examples

<!--
  These are used as few-shot examples for the SkillRouter LLM classifier.
  Include examples in the project's primary language(s). Aim for 5-10 diverse phrasings.
-->

- "[example user message]"
- "[example user message — alternative phrasing]"
- "[another phrasing]"

### Anti-patterns (NOT this skill)

<!--
  Messages that might seem like this skill but should NOT trigger it.
  Helps the router avoid false positives.
-->

- "[message that should go to regular chat instead]"
- "[message that belongs to a different skill]"

## Parameters

<!--
  What structured data does this skill need to operate?
  extractParams() uses LLM to pull these from the free-text message.
  Mark which params can be auto-detected from campaign context.
-->

| Parameter | Type | Required | Auto-detect | Description |
|-----------|------|----------|-------------|-------------|
| [param1] | string | yes | no | [description] |
| [param2] | number | no | yes (from character sheets) | [description, default] |

### Auto-detection Logic

<!--
  How the skill fills in missing parameters from campaign context.
  Code logic, not LLM — must be deterministic.
-->

- **[param]**: [how it's detected, e.g., "count PC sheets in session, use as partySize"]

## Plan Structure

<!--
  What does the plan look like when shown to the GM?
  Define the schema and a concrete example.
-->

### Plan Schema

```typescript
interface [SkillName]Plan extends SkillPlan {
  metadata: {
    [key: string]: [type]; // skill-specific metadata
  };
}
```

### Plan Example

<!--
  A realistic example of what the GM sees in the approval UI.
-->

```
┌─────────────────────────────────┐
│ [icon] [Plan Title]             │
│ [summary line]                  │
│                                 │
│ Steps:                          │
│  ○ [Step 1 label]               │
│  ○ [Step 2 label]               │
│  ○ [Step 3 label]               │
│                                 │
│  [✓ Approve]  [✗ Reject]        │
└─────────────────────────────────┘
```

## Execution Steps

<!--
  The core of the skill. Define each step of the pipeline.
  For each step, specify:
  - What it does
  - CODE vs LLM vs TOOL — who does the work
  - Input/output
  - Error handling
-->

### Step 1: [Name]

- **Actor**: CODE | LLM | TOOL
- **Action**: [what happens]
- **Input**: [what data is needed]
- **Output**: [what is produced]
- **Tools used**: [tool names, if any]
- **On error**: [what to do if this step fails]

### Step 2: [Name]

- **Actor**: CODE | LLM | TOOL
- **Action**: [what happens]
- **Input**: [from step 1 output + context]
- **Output**: [what is produced]
- **Tools used**: [tool names, if any]
- **On error**: [what to do]

<!--
  Add more steps as needed. Typical skill has 3-7 steps.
-->

## Validation Rules

<!--
  What validatePlan() checks before showing the plan to GM.
  These are hard constraints — if violated, the plan is rejected.
-->

- **V-001**: [rule, e.g., "Active page must exist"]
- **V-002**: [rule, e.g., "Step count must not exceed 20"]
- **V-003**: [rule, e.g., "All SRD slugs must be valid"]

## LLM Prompts

<!--
  Define the specialized prompts used at each LLM step.
  Keep them focused — each prompt should do ONE thing.
-->

### extractParams prompt

```
[System prompt for parameter extraction]
```

### [step-specific] prompt

```
[System prompt for this creative step]
```

## WS Events

<!--
  What events does this skill emit beyond the standard skill framework events?
  Most skills only need the standard: ai:skill-plan, ai:skill-step, ai:skill-complete.
  Add custom events only if the skill needs unique UI behavior.
-->

Standard events only / Custom events:
- [custom event if needed]

## Edge Cases

- **[scenario]**: [how the skill handles it]
- **[scenario]**: [how the skill handles it]

## Test Scenarios

<!--
  Key scenarios to verify the skill works correctly.
  Focus on the plan generation and execution, not individual tool testing.
-->

1. **Happy path**: [describe basic scenario + expected plan + expected result]
2. **Missing context**: [e.g., no character sheets → skill asks for party info]
3. **GM rejects plan**: [feedback → re-plan flow]
4. **Partial failure**: [e.g., 3 of 4 NPCs created, 4th fails → graceful degradation]
