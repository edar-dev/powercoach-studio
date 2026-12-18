# Coach–Athlete — Open Product Decision Recommendation Package

**Status:** Recommendation package — not approved  
**Purpose:** Make the remaining product/privacy decisions explicit and provide a controlled path to close the preparation gates.  
**Scope:** Documentation and product decisions only. This document does not authorize implementation, schema changes, migrations, deployment, merge, or release.

## 1. Decision summary

| Gate | Recommended disposition | Approval state | Implementation consequence |
|---|---|---|---|
| R-01–R-59 traceability | Adopt the controlled re-baseline BASE-001–BASE-106 only if the original ID-to-statement register cannot be recovered after a bounded repository/history search. Preserve the old R identifiers as unresolved historical references; do not create aliases. | Open — product-owner approval required | No implementation task may claim R-01–R-59 coverage until the baseline and crosswalk are approved. |
| UX-01 AthleteProfile identity and onboarding | Adopt PD-UX-01 invite-first: Coach invites from an owned Customer without searching/selecting/creating/claiming AthleteProfile; acceptance reuses only a profile already linked to the accepting Auth user or creates/links one atomically. No unlinked-profile discovery, claim or auto-merge. | Resolved — superseded by approved PD-UX-01 | Do not implement the former explicit claim/manual-resolution flow. See `coach-athlete-experience.md` and first-slice preparation for remaining identity-binding design gates. |
| UX-02 Coach identity disclosure | Invitation shows only an optional explicitly configured Coach display name; otherwise use generic fallback. Never expose Auth email, phone, bio, avatar, website, subscription or Customer data. | Resolved — approved PD-UX-02 | Invitation projection and email template must follow the allowlist; D-05 legal/privacy gate remains separate. |
| UX-03 Publication media | Exclude publication media from MVP. CA-13/CA-40 and media-specific tests are deferred; CA-28 and no-media publication flow have no media dependency. Existing user-backup Storage is unaffected. | Resolved — approved PD-UX-03 | Reopen only through an approved scope change; preserve unrelated existing Storage behavior. |

### UX-05 — Customer mapping creation timing

**Status:** Approved by the Project Owner on 2026-12-18.

Create the Customer→AthleteProfile mapping only during successful verified invitation acceptance. Do not create an unbound/provisional mapping when sending an invitation. The Pending invitation is anchored to the Coach-owned Customer context. Acceptance revalidates Customer ownership/state, resolves/reuses or creates the AthleteProfile for the authenticated user, then creates the mapping and activates the relationship atomically with invitation state transitions. This decision rejects provisional mapping at invitation time. Physical schema, FK design and mapping archive/reactivation/cardinality remain technical design work.

### UX-04 — Competing invitation correlation by normalized email

**Status:** Approved by the Project Owner on 2026-12-18.

Pending invitations with the same normalized recipient email are competing invitations until acceptance. Compare case-insensitively using `lower(trim(email))`; do not fold provider-specific aliases. The issued recipient is immutable. A successful acceptance invalidates every other Pending invitation in the same normalized-email group atomically. Email is only a temporary invitation-correlation key; Auth user ID and the linked AthleteProfile are authoritative after acceptance. An Auth email change before acceptance requires revoke/reissue; later email changes do not alter the established mapping. Different-address invitations are not assumed to belong to the same person.

The product comparison rule is approved. Supabase Auth canonicalization compatibility, persistence schema, mapping lifecycle and transaction/lock design remain technical gates; this decision does not authorize implementation.

## 2. R-01–R-59 controlled re-baseline

### Adopted decision

**Option A is adopted.** A block prevents a new relationship, not the creation of a Pending invitation when the target identity is unknown. If an exact existing mapping identifies the Athlete, check the block before invitation creation/delivery. Otherwise, do not perform email-based profile lookup; allow the Pending invitation and enforce the block after verified Auth-linked profile resolution during acceptance. A blocked acceptance invalidates the same-email Pending group and creates no mapping or relationship. Options B and C are rejected because they violate the approved identity/privacy boundary.

### Acceptance criteria after decision

- The approved decision explicitly allows a Pending invitation when no explicit mapping exists, while preventing acceptance and relationship creation.
- No implementation resolves an AthleteProfile by recipient email, name or phone.
- A blocked Coach cannot establish a new relationship.
- Acceptance checks the block only after Auth-user-linked profile resolution and creates no mapping/relationship on rejection.
- If an exact existing mapping identifies the target Athlete at invitation creation, the server checks the block before enqueueing email.
- API responses do not disclose the existence of a block or blocked AthleteProfile to an unrelated Coach.
- The requirements baseline, P2/P3/P4 contracts, verification catalogue, RTI package and feature-activation gate are updated consistently.

The product-policy conflict is closed by PD-UX-08. Invitation activation still depends on implementing and verifying the block table/checks and the other CA-02/Auth/security gates. This is no longer an open product decision.
