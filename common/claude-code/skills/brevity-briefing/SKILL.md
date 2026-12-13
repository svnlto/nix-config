---
name: brevity-briefing
description: >-
  Use when writing a short update people will skim, often on a phone: a team or
  stakeholder update, newsletter item, chat or email announcement, "why it
  matters" summary, Axios-style or Smart Brevity format. NOT for strategy or
  decision documents (`strategic-writing`), ADRs (`writing-adrs`), or daily
  standup notes.
metadata:
  domain: writing
  source: https://github.com/surendranb/writing-skills (MIT, adapted)
  related-skills: doc-standards, de-ai
---

# Brevity Briefing

Tell one chosen reader what is new and why it matters to them, then stop. The
format follows the book *Smart Brevity* (VandeHei, Allen, Schwartz, 2022).

Before writing, name the reader. Keep what is new or urgent to them and cut
what they already know. If the reader is unclear, ask.

## Shape

In this order:

1. **Headline**, bold. At most 10 words and 60 characters, stating a concrete
   fact.
2. **What's new.** One sentence, its own paragraph, no label. The single thing
   to remember, adding a fact the headline does not state. If the reader must
   act, this is the action and its deadline.
3. **Why it matters:** this literal label in bold, then one or two sentences on
   the effect on the reader, not on the author.
4. **Optional blocks**, each opening with a short bold label that fits its
   content: **By the numbers:**, **Yes, but:**, **The bottom line:**. Bullets
   for parallel details.
5. **Go deeper:** last, and only if a real link or document exists.

The body stays under 200 words.

## Rules

- Every statement traces to the source. Do not fill in a reason, consequence
  or plan the source does not give.
- Say each fact once. A deadline in the lead does not return in a later block.
- Keep limits the reader needs to judge the claim, such as a small sample.
- Use words you would say aloud. No "I wanted to share a quick update".

## Example

**Before:** "The Q3 customer survey results came in last week. Overall
satisfaction rose from 72% to 81%. However, response rates fell from 30% to
18%. The biggest complaint was slow support response times, mentioned by 40% of
respondents. The full report is in the shared drive under Surveys/Q3."

**After:**

> **Customers are happier, but support is too slow**
>
> Satisfaction in the Q3 customer survey rose from 72% to 81%.
>
> **Why it matters:** Slow support response was the biggest complaint, named by
> 40% of respondents.
>
> **Yes, but:** Response rates fell from 30% to 18%, so the sample is smaller.
>
> **Go deeper:** Shared drive, Surveys/Q3.

Run the `de-ai` skill on the draft last. The labels above stay.
