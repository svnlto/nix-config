---
name: de-ai
description: >-
  Use when text reads as AI-written and should not: "de-AI this", "make it
  sound human", "remove the AI tells", "this sounds like ChatGPT", or as a last
  check on prose an agent drafted for other people. NOT for shortening a wordy
  document or removing repetition across sections (that is the `devex-writer`
  agent).
metadata:
  domain: writing
  source: https://github.com/surendranb/writing-skills (MIT, adapted)
  related-skills: doc-standards, writing-clearly-and-concisely
---

# De-AI

Replace every generic, important-sounding phrase with the specific fact, or
cut it. Facts, numbers, caveats and meaning stay exactly as they were.

## Precedence

This pass runs last and yields to what came before it:

1. The writing context defined in `doc-standards` ("Context"), including its
   `punctuation` key.
2. The skill or template that shaped the draft. Required sections, labels and
   "should" phrasing stay.
3. The rules below.

## Tells

| Tell | Fix |
|------|-----|
| Puffery: "stands as a testament", "plays a pivotal role", "underscores" | Cut, unless the text proves it |
| Inflated verbs: "serves as", "functions as", "boasts" | "is", "has" |
| Trailing "-ing" judgment: ", ensuring reliability", ", fostering trust" | Cut, or give it a sentence with evidence |
| "Not just X, but Y"; "isn't X, it's Y" | State Y, unless a reader really believes X |
| Reflexive triples | Keep only the items that are real |
| "Experts agree", "industry reports" | Name the source or cut the claim |
| "Delve", "landscape", "crucial", "leverage", "seamless", opening "Additionally" | The plain word, or nothing |
| "Great question", "I hope this helps", "Let me know if" | Cut |
| "Despite these challenges", closing line that restates or moralises | End on the last real fact |
| Emoji bullets, title-case headings, bold everywhere | Sentence case; bold only what must be found |

## Rules

- A claim with no support in the text goes. Rewording it keeps the problem:
  "fosters velocity" to "gives faster delivery" is still unproven.
- A synonym of the same weight is not a fix ("crucial" to "essential").
- Real limits and caveats are facts. "Rollback is not guaranteed" stays.
- Never invent a detail to replace filler. If a cut leaves a gap the reader
  needs filled, flag it in brackets at the end.
- Formal tone and correct grammar are not tells. Do not add slang or errors.

## Example

**Before:** "The new policy serves as a framework for remote work, ensuring
flexibility, accountability, and alignment across teams. Core hours are 10:00
to 15:00, and managers approve schedules weekly."

**After:** "The new policy sets the rules for remote work. Core hours are 10:00
to 15:00, and managers approve schedules weekly."

## Check before delivering

- Every remaining claim is backed by the source text.
- Every number, name and caveat from the input is still there.
- The last sentence adds information.
