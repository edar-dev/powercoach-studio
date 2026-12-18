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

**Status: Resolved — superseded by approved PD-UX-01 invite-first onboarding.**

- Coach starts from a Customer record owned by that Coach and supplies the invitation recipient email.
- Coach does not search, browse, select, create or claim an AthleteProfile.
- The invitee must authenticate and verify the invited email before acceptance.
- Acceptance reuses only an AthleteProfile already linked to the accepting Auth user; otherwise it creates and links one atomically with relationship activation.
- No unlinked historical profile is exposed, claimed, selected or auto-merged. Email/name equality is not identity proof.
- Customer-to-AthleteProfile mapping remains explicit, Coach-scoped and separate from the Auth identity.
- Auth account linking is unique and atomic; a profile cannot be linked to two Auth users.
- Duplicate detection or consolidation of unlinked historical profiles is outside this onboarding flow and requires a separately authorized process.

The former recommendation for an explicit pre-acceptance profile claim/manual-resolution flow is superseded and must not be implemented.

**Acceptance evidence**
- A valid invitation with no profile creates exactly one profile and relationship atomically.
- An existing profile already linked to the accepting Auth user is reused.
- An unlinked profile is never linked solely because email or name matches.
- No response discloses candidate or unrelated profile data.
- A profile linked to another Auth user cannot be claimed by the accepting user.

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

### UX-06 — Customer deleted or no longer owned before acceptance

**Status:** Resolved — approved by the Project Owner on 2026-12-18 (PD-UX-06).

At acceptance time, if the referenced Customer no longer exists or is no longer owned by the inviting Coach, acceptance fails closed and the invitation transitions atomically to `Invalidated`. No AthleteProfile is created or linked, no Customer–Athlete mapping is created, and no relationship is activated. No partial side effects are permitted. This decision closes the product question; transaction/schema/locking design and runtime verification remain open.

### UX-07 — Existing active relationship at acceptance

**Status:** Resolved — approved by the Project Owner on 2026-12-18 (PD-UX-07).

Reject acceptance when the authenticated identity resolves to an Athlete who already has an Active Coach–Athlete relationship. Preserve that relationship, create no profile link/mapping/new relationship, and atomically invalidate every Pending invitation in the same normalized-email group, including the attempted invitation. Identity resolution must use the Auth-linked Athlete identity; email alone must not discover or claim an unlinked profile. Technical concurrency, schema and transaction proof remain open.

## 9. OPEN-PD-CA-01 — Athlete block versus invite-first identity privacy

**Status:** Approved — Option A adopted by the Project Owner under the standing instruction to proceed with the recommended solution (2026-12-18).  
**Conflict:** The product baseline says an Athlete block prevents a Coach from creating a new invitation and from completing acceptance. The approved invite-first contract deliberately prevents resolving an AthleteProfile from recipient email at invitation creation. A block is stored against the explicit Coach/Auth-user and AthleteProfile identities. For a first-time or differently addressed invite, the server cannot know whether the recipient is the blocked Athlete without performing the prohibited email-based profile lookup.

### Options

| Option | Behavior | Benefits | Trade-off |
|---|---|---|---|
| A — Acceptance-time block only (recommended) | Permit creation/delivery of a Pending invitation when the target identity is unknown. At acceptance, resolve the authenticated Auth-linked AthleteProfile, check the Coach/Athlete block, and reject without creating mapping/relationship if blocked. When an exact existing mapping already identifies the Athlete, reject invitation creation immediately. | Preserves invite-first privacy and Auth-user identity rules; no email-based profile lookup; block always prevents a new relationship. | A blocked Athlete may still receive an invitation email for an unmapped Customer; this does not meet the literal “cannot create invitation” wording. |
| B — Email-based block lookup | Resolve the recipient email to Auth user/Profile at invitation creation and check the block table. | Can prevent delivery to a known blocked recipient. | Conflicts with the approved no-email-based AthleteProfile lookup/privacy boundary; risks identity enumeration and stale-email behavior. Not recommended. |
| C — Email-address block list | Store a normalized recipient-email block key and check it at invitation creation. | Can prevent invitations to the exact blocked address without resolving a profile. | Changes block identity from AthleteProfile to an email address; email changes/aliases bypass it and it conflicts with Auth-user identity semantics. Requires a product redesign. |
| D — Keep invitation capability disabled until another identity-safe design is approved | Do not expose create/resend/accept until the block rule can be enforced without violating identity privacy. | Preserves all approved requirements without weakening either side. | Delays the invitation capability; does not itself resolve the product rule. |

### Recommendation

Adopt **Option A** if the product owner accepts the distinction between *creating an invitation* and *establishing a relationship*: block is an authorization barrier to acceptance/relationship creation, while a pending invitation may be created when identity is not yet known. For an exact existing mapping, the block can be checked at invitation creation. If the literal no-invitation behavior must remain absolute for every possible recipient, choose Option D until a new identity-safe product model is approved. Do not implement Option B or C without an explicit product/privacy change.

### Acceptance criteria after decision

- The decision explicitly states whether a blocked Athlete may receive a Pending invitation when no explicit mapping exists.
- No implementation resolves an AthleteProfile by recipient email, name or phone.
- A blocked Coach cannot establish a new relationship.
- If Option A is selected, acceptance checks the block only after Auth-user-linked profile resolution and creates no mapping/relationship on rejection.
- If an exact existing mapping identifies the target Athlete at invitation creation, the server checks the block before enqueueing email.
- API responses do not disclose the existence of a block or blocked AthleteProfile to an unrelated Coach.
- The requirements baseline, P2/P3/P4 contracts, verification catalogue, RTI package and feature-activation gate are updated consistently.

The product-policy conflict is closed by PD-UX-08. Invitation activation still depends on implementing and verifying the block table/checks and the other CA-02/Auth/security gates. This is no longer an open product decision.
