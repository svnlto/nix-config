---
name: blameless-postmortem
description: >-
  Use when writing or reviewing the document that follows a resolved incident:
  postmortem, post-incident review, outage write-up, root cause analysis (RCA),
  or lessons learned after downtime, data loss, a rollback or a missed alert.
  NOT for running a live incident (triage, severity, status updates) or for
  debugging a cause that is still unknown.
metadata:
  domain: writing
  source: https://github.com/surendranb/writing-skills (MIT, adapted)
  related-skills: doc-standards, de-ai
---

# Blameless Postmortem

Record what happened, what it cost, why the system allowed it, and who fixes
what. Follows Google's SRE practice (SRE Book ch. 15, SRE Workbook ch. 10).

Assume everyone acted in good faith on the information they had. Name the gap
in the system, never a person or team, as a cause.

## Template

If the team has its own template, use it and apply the field rules below.
Otherwise fill every field; write `[TBD: what is needed]` where the input has
no answer. Never invent numbers, owners or ticket IDs.

```markdown
# <Service> postmortem: <what failed>

**Date:** YYYY-MM-DD
**Authors:** <names>
**Status:** <draft | in review | complete, actions in progress>

## Summary
## Impact
## Root causes
## Trigger
## Detection
## Resolution
## Action items

| Action | Type | Owner | Ticket |
|--------|------|-------|--------|

## Lessons learned
### What went well
### What went wrong
### Where we got lucky

## Timeline (YYYY-MM-DD, all times <timezone>)
## Supporting information
```

## Field rules

| Field | Rule |
|-------|------|
| Summary | One or two sentences: what failed, for how long, under what conditions |
| Impact | Numbers with units: users, requests, revenue, duration. Label estimates |
| Root causes | Latent conditions that let the failure through. "Human error" is never one: ask what let the error reach production |
| Trigger | The event that exposed the root causes, kept separate from them |
| Detection | The alert or person that found it. If a person beat monitoring, add a `detect` action |
| Resolution | Each step that reduced or ended the impact, in order |
| Action items | Type is prevent, mitigate, detect, repair, investigate or process. One named owner, one ticket, a verifiable end state. At least one prevent or mitigate |
| Where we got lucky | What could have made it worse and did not. `[TBD: ask responders]` if the input is silent |
| Timeline | 24-hour `HH:MM`, one timezone stated in the heading. Start before the outage; mark **outage begins** and **outage ends**. Link logs, do not paste them |

## Language

- Names may appear in the timeline to record who did what, never next to a
  cause. "Alex should have tested it" becomes "No check validated the config
  before production".
- Replace judgment ("careless", "failed to") and drama ("disaster") with data.
- "Improve monitoring" and "be more careful" are not actions. Name the alert
  and its threshold, or the check and where it runs.
- Lessons are facts from this incident, not maxims.

Run the `de-ai` skill on the draft last.
