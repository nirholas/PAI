---
title: Architecture Decision Records
description: Where PAI records architecture, security-posture and governance decisions, and how to add one.
---

# Architecture Decision Records

An **Architecture Decision Record** (ADR) is a short document that captures
one significant decision: what changed, why, and what the alternatives were.
[Governance](../governance.md#3-how-decisions-are-recorded) requires one for
any change to architecture, security posture, or governance itself.

## Where they live

ADRs are Markdown files in this directory, named by a four-digit sequence
number and a slug:

```
docs/src/adr/NNNN-<slug>.md
```

Numbers are never reused. A superseded ADR stays in place and gains a line
pointing at the ADR that replaces it.

## When to write one

Write an ADR before merging a change that:

- alters the architecture described in [Architecture overview](../architecture/overview.md);
- changes PAI's security posture (see [Security](../security.md));
- amends [Governance](../governance.md).

When in doubt, write one: it is cheaper than relitigating the decision later.

## What an ADR contains

- **Context:** the problem and the constraints.
- **Decision:** what is changing, and what the new text or behavior will be.
- **Consequences:** what gets easier, what gets harder, and what it costs.

The maintainer must explicitly approve an ADR before the change it
describes is merged.

## Index

No ADRs have been recorded yet. New records are listed here in sequence order.
