<!--
Write a record only for a decision someone would otherwise reopen: a choice between real
alternatives, a boundary, a rule a later change could break. A tuning value, a slice's
mechanics, or a trial that was reverted goes in the plan or the commit message instead. Keep
it to ~60 lines; when it runs longer, the detail belongs in the code, the plan or a test.
Amend the record a choice belongs to rather than writing a new one beside it.
-->

# NNNN. <short title, e.g. "Use Postgres over SQLite">

- **Date:** YYYY-MM-DD
- **Status:** proposed | accepted | superseded by `NNNN-slug.md`

## Context

What forced a decision? Constraints, requirements, what we knew at the time. Written so it still
makes sense to someone — or some agent — reading it in a year with none of today's context.

## Decision

What we're doing, stated in one or two sentences, in the active voice.

## Alternatives considered

- **X** — rejected because …
- **Y** — rejected because …

The rejections are the valuable part. They're what stops the same debate from being reopened, and
what tells an agent proposing "have you considered X?" that yes, we did.

## Consequences

What this makes easy, what it makes hard, and what we'll have to revisit if assumptions change.
