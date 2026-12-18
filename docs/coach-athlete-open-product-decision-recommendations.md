# Coach–Athlete — Open Product Decision Recommendation Package

**Status:** Recommendation package — not approved  
**Purpose:** Make the remaining product/privacy decisions explicit and provide a controlled path to close the preparation gates.  
**Scope:** Documentation and product decisions only. This document does not authorize implementation, schema changes, migrations, deployment, merge, or release.

## 1. Decision summary

| Gate | Recommended disposition | Approval state | Implementation consequence |
|---|---|---|---|
| R-01–R-59 traceability | Adopt the controlled re-baseline BASE-001–BASE-106 only if the original ID-to-statement register cannot be recovered after a bounded repository/history search. Preserve the old R identifiers as unresolved historical references; do not create aliases. | Open — product-owner approval required | No implementation task may claim R-01–R-59 coverage until the baseline and crosswalk are approved. |
| UX-01 AthleteProfile identity and onboarding | Adopt PD-UX-01 invite-first: Coach invites from an owned Customer without searching/selecting/creating/claiming AthleteProfile; acceptance reuses only a profile already linked to the accepting Auth user or creates/links one atomically. No unlinked-profile discovery, claim or auto-merge. | Resolved — superseded by approved PD-UX-01 | Do not implement the former explicit claim/manual-resolution flow. See `coach-athlete-experience.md` and first-slice preparation for remaining identity-binding design gates. |
| UX-02 Coach identity disclosure | Disclose only the minimum identity necessary to recognize the inviting Coach. Recommended default: Coach display name only, and only if a verified, user-managed display name exists. Do not expose phone, bio, avatar, website, subscription or Customer data in invitation UI/email by default. | Open — privacy/product approval required | Invitation templates and projections must not be finalized until disclosure is approved. |
| UX-03 Publication media | Support only Coach-supplied media explicitly attached to a publication; store private immutable object revisions and reference the exact revision from the publication snapshot. No public URL, arbitrary remote URL, or implicit import. Do not set MIME, size, dimension, count or duration limits without product and platform evidence. | Open — product/platform approval required | Media UX, validation, storage policy and operational sizing remain blocked until limits and supported media types are decided. |

### UX-04 — Competing invitation correlation by normalized email

**Status:** Approved by the Project Owner on 2026-12-18.

Pending invitations with the same normalized recipient email are competing invitations until acceptance. Compare case-insensitively using `lower(trim(email))`; do not fold provider-specific aliases. The issued recipient is immutable. A successful acceptance invalidates every other Pending invitation in the same normalized-email group atomically. Email is only a temporary invitation-correlation key; Auth user ID and the linked AthleteProfile are authoritative after acceptance. An Auth email change before acceptance requires revoke/reissue; later email changes do not alter the established mapping. Different-address invitations are not assumed to belong to the same person.

The product comparison rule is approved. Supabase Auth canonicalization compatibility, persistence schema, mapping lifecycle and transaction/lock design remain technical gates; this decision does not authorize implementation.

## 2. R-01–R-59 controlled re-baseline

### Recommendation
Use `coach-athlete-requirement-rebaseline-proposal.md` as the candidate source of truth for the missing early requirement statements only after a bounded attempt to recover the original R-01–R-59 register from repository history, branches, PR artifacts and project documentation.

If the original mapping remains unavailable:
1. Approve BASE-001–BASE-106 as a controlled re-baseline, including an explicit statement that this is a replacement baseline, not a reconstruction of the original identifier mapping.
2. Keep R-01–R-59 marked as legacy unresolved identifiers in the traceability document.
3. Create a reviewed crosswalk from each BASE item to the relevant current product requirement, design section, verification case and implementation task.
4. Record supersession and provenance; do not silently renumber BASE items as R items or assert one-to-one equivalence.
5. Update all phase status summaries only after the crosswalk is reviewed.

### Acceptance evidence
- Search scope and repositories/refs examined are recorded.
- Product owner explicitly approves either recovery of the original register or the controlled re-baseline.
- Every BASE item has disposition: retained, merged (with rationale), superseded, deferred, or rejected.
- No unresolved legacy R identifier is represented as verified coverage.
- Traceability validation reports no duplicate identifiers and no dangling BASE references.

### Consequence
This gate blocks a defensible claim of complete requirements traceability. It need not block unrelated documentation work.

## 3. UX-01 — AthleteProfile identity and onboarding

### Recommended product behavior
- Invitation remains the entry point for Coach–Athlete collaboration.
- The Coach selects an existing Customer record and provides the invitation recipient email; this does not create or expose a global athlete directory.
- A pre-existing AthleteProfile may be linked only through an explicit, server-validated claim/acceptance process.
- If no profile exists for the verified recipient, create the AthleteProfile as part of the same atomic acceptance flow.
- If exactly one eligible unclaimed profile is identified by a trusted, non-email identity proof, present an explicit claim step; do not silently attach it.
- If zero or multiple candidate profiles exist, fail closed. Do not merge, select by name, or use email equality as proof of identity. Route to a documented support/manual resolution process that does not disclose other profiles.
- Auth account linking must be unique and atomic. A profile must not be linked to two Auth users.
- Customer-to-AthleteProfile mapping remains explicit, Coach-scoped and separate from the global AthleteProfile.
- Duplicate detection may generate a private warning for an authorized operator, but consolidation remains a separate explicit operation with audit history.

### Important boundary
The current product baseline establishes that AthleteProfile may exist without an Auth account and that acceptance must not create duplicates. It does not define a safe global identity proof or profile-discovery mechanism. The recommendation deliberately avoids inventing one.

### Acceptance criteria for approval
- Given a valid invitation and no existing profile, acceptance creates exactly one profile and one relationship atomically.
- Given an existing profile already linked to the accepting Auth user, acceptance reuses it without duplication.
- Given a candidate profile not linked to the accepting Auth user, the system never links it solely because email or name matches.
- Given ambiguous candidate profiles, acceptance does not disclose candidate data and does not create a speculative mapping.
- Given a profile linked to another Auth user, acceptance fails without revealing the other user's identity.
- All profile claim/link actions are auditable and idempotent.
- Customer data remains private to its owning Coach and is never exposed through profile matching.

### Open sub-decision
The trusted proof required to claim an existing unlinked AthleteProfile is not established by the current baseline. Recommended MVP fallback: do not support claiming an arbitrary pre-existing unlinked profile unless the invitation can be bound to that profile through a verified, non-ambiguous server-side process. Otherwise create a new profile and leave duplicate resolution to a separately authorized workflow.

## 4. UX-02 — Coach identity disclosure

### Recommended disclosure policy
- Invitation email and in-app invitation show the Coach display name only when available and explicitly designated for this purpose.
- If no approved display name exists, use neutral wording identifying the invitation as coming from a PowerCoach Studio Coach; do not substitute Auth email or legal name automatically.
- Do not disclose phone, bio, avatar, website, subscription plan, Customer name, Customer notes or other Coach profile data by default.
- Do not include sensitive Athlete data, workout details, measurements or relationship history in invitation email.
- The invitation email must provide a safe route into the authenticated application; the email itself is not authorization.
- The recipient must authenticate and verify the invited email before acceptance.
- A revoked, expired, rejected or already-consumed invitation must not remain actionable through an old email link.

### Acceptance criteria for approval
- The invitation projection contains only approved display fields.
- Missing display name produces neutral fallback copy.
- No private Coach or Customer field appears in email payloads, logs or analytics.
- Email links contain no raw long-lived authorization token in analytics/referrer-visible contexts; token handling follows the approved token security design.
- Acceptance always rechecks verified email, invitation state and expiry server-side.

### Privacy review
D-05 remains an external legal/privacy gate. This recommendation is a minimization default, not a substitute for privacy/legal approval or a lawful-basis assessment.

## 5. UX-03 — Publication media

### Recommended MVP boundary
- Media is optional and attached explicitly by the Coach to a publication.
- Only Coach-supplied media is in scope; no external URL embedding, remote fetch, public bucket, social import or Athlete upload in the publication flow.
- Each upload creates a new immutable private object revision. Object keys are never reused.
- The publication snapshot references the exact media revision; replacing media requires a new publication version.
- Access is granted only after relationship/publication authorization and through short-lived signed URLs.
- Withdrawal/revocation rules follow publication and relationship access policy. Revocation immediately prevents new media URL issuance.
- Media deletion and retention follow D-05; no retention duration is invented here.

### Decisions deliberately left open
The following must be decided with product and Platform/Security evidence before implementation:
- Supported media types and whether video is in MVP.
- Maximum file size, image dimensions, video duration and upload count per publication.
- Client-side resizing/transcoding requirements and accepted formats after processing.
- Malware/content scanning requirements and failure behavior.
- Upload retry/resume behavior and orphan-object cleanup.
- Storage, egress and processing capacity assumptions.
- Accessibility requirements for captions, alt text or transcripts where applicable.

### Acceptance criteria for approval
- Publication snapshot resolves only the exact immutable media revision selected at publication time.
- Replacing or removing media from a draft cannot mutate an already published snapshot.
- Unauthorized users cannot list objects or obtain signed URLs.
- Revoked relationships cannot obtain new media URLs.
- Expired signed URLs cease to provide access.
- Failed or abandoned uploads cannot become visible in a publication.
- Media limits are explicit, testable and supported by Platform capacity/security review before they are exposed in UX.

## 6. Cross-document changes required after approval

| Artifact | Required update |
|---|---|
| Requirements traceability | Mark R-01–R-59 source status; add BASE crosswalk and disposition evidence. |
| P2 database/security design | Confirm identity claim constraints, uniqueness, mapping lifecycle, media metadata and access policy. |
| P3 backend/integration design | Specify profile claim/create command, ambiguity errors, invitation disclosure projection and media upload/resolve contracts. |
| P4 Flutter/UX design | Specify invite-first onboarding states, privacy-safe invitation UI/email, upload/validation states and error copy. |
| P5 implementation handover | Add/adjust task dependencies and acceptance evidence; do not estimate until scope/limits are approved. |
| Verification catalogue | Add tests for ambiguous identity, duplicate claims, disclosure minimization, unsupported/oversized media, orphan upload and revoked media access. |
| Decision register | Record approver, date, rationale, scope and superseded alternatives for each accepted recommendation. |

## 7. Readiness impact

The overall status remains **NOT READY FOR IMPLEMENTATION**.

These recommendations do not close the gates by themselves. Closure requires explicit approval and corresponding updates to the relevant design and verification artifacts. Separately, remote Supabase parity and an isolated disposable PostgreSQL/Supabase verification environment remain Platform/Database Engineering responsibilities. No local execution by the product owner is assumed.

No application code, executable migration, remote database object, RLS policy, Storage configuration, CI workflow or deployment is authorized by this document.



## 8. Decision disposition — superseding recommendation status (2026-12-17)

**Decision authority:** The Product Owner instructed the team to proceed using the recommended solution for all decisions and explicitly requested completion of the work required to reach implementation readiness. The recommendations below are therefore adopted as the working product baseline for this project. This is a product-scope decision record, not a legal approval or evidence of technical execution.

| Gate | Adopted disposition | Status |
|---|---|---|
| R-01–R-59 | Adopt BASE-001–BASE-106 as the controlled early-requirement baseline. Legacy R-01–R-59 remain historical/unrecoverable identifiers and are not aliases. D-01–D-03 cross-references must point to the canonical behavior/BASE references rather than inventing old-ID mappings. | Product decision adopted; traceability migration required |
| PD-UX-01 | Invite-first identity. On acceptance, reuse only the AthleteProfile already linked to the authenticated user; otherwise create one new profile atomically. Never discover/claim an arbitrary unlinked profile by email/name. Ambiguous/unlinked historical profiles fail closed and remain for a separately authorized manual resolution process. | Product decision adopted |
| PD-UX-02 | Invitation UI/email may show only an explicitly configured Coach display name. If absent, use neutral generic Coach wording. Never expose Auth email, phone, bio, avatar, website, subscription or Customer data by default. | Product decision adopted; privacy review remains a release/legal gate |
| PD-UX-03 | Publication media is **deferred from MVP**. No media upload, media picker, media preview, remote URL embedding or media-resolution implementation is included in MVP. Retain the future design direction (private immutable revisions, exact snapshot reference, signed URLs) as a later-scope constraint only. | MVP scope decision adopted; media implementation removed from MVP |

### Implementation consequences
- Update P2/P3/P4/P5 and the verification catalogue to reflect the adopted decisions.
- Remove media upload/Storage work from MVP task acceptance and MVP readiness. Keep security design notes as future-scope guidance, not a dependency for MVP.
- Existing invitation and relationship flows must use the new invite-first profile behavior and minimum disclosure projection.
- Preserve the no-auto-link/no-auto-merge invariant. A new AthleteProfile is created only inside the successful, verified acceptance transaction when no profile is already linked to that Auth user.
- The BASE inventory becomes the canonical early requirement source. This does not claim that BASE IDs correspond one-to-one with the former R-01–R-59 identifiers.

### Remaining non-product gates
D-05 legal/privacy approval remains required before enabling deletion/retention-sensitive production behavior and release. Remote Supabase parity and disposable PostgreSQL/Supabase replay/RLS/concurrency evidence remain engineering gates before applying or deploying executable migrations. D-07/D-09/D-10 remain operational/release gates for numeric SLO/recovery, production email provider setup and capacity sizing. These are not silently marked complete.


**Identifier clarification:** `PD-UX-01`–`PD-UX-03` identify product decision gates. They are distinct from the P4 screen inventory IDs `UX-01`–`UX-24`.
