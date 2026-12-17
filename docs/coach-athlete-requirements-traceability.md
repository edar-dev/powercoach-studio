# Coach–Athlete — Requirements Traceability Baseline

**Status:** Initial range-level traceability; row-level verification remains open  
**Product source:** `coach-athlete-experience.md`  
**Scope:** Preparation-only. This matrix does not claim implementation or executed tests.

## 1. Traceability rules

Every requirement R-01–R-233 must ultimately have:
- priority and scope classification (MVP, deferred/non-goal, external gate);
- one or more user stories/journeys;
- one or more design references;
- test case IDs and verification level;
- affected domain/components and dependencies;
- implementation status (not started until separately authorized);
- relevant decision/ADR where applicable.

The matrix below maps requirement groups to the current design package. It is a range-level index, not proof that each individual requirement has already passed row-level review. Any uncovered individual requirement remains open.

## 2. Requirement group mapping

| Requirement group | Domain / intent | Product source | Design artifacts | Verification required |
|---|---|---|---|---|
| R-01–R-30 | Identity, Customer mapping, invitations, relationship lifecycle | Sections 1–4 | P2 §§3–4; P3 §§2–5; P4 COACH-01/02, ATHLETE-01 | DB/RLS, invitation state, identity and concurrency tests |
| R-31–R-59 | Publication, execution, revocation, correction and access lifecycle | Sections 5–9 | P2 §§5–8; P3 §§2–5; P4 COACH-03/04/05, ATHLETE-02/03/04/05 | Snapshot immutability, execution lifecycle, revocation race and revision tests |
| R-60–R-65 | Progressive activation and migration | Section 10.1 | P2 DB-20; P3 §12; P5 EP-09 | Feature-flag/API denial, idempotent migration, interruption/retry and rollback tests |
| NFR-01–NFR-13 | Security, idempotency, compatibility and migration quality | Section 17 | P2 §§7–10; P3 §§3–8; P5 §§5–7 | RLS, idempotency, migration and compatibility tests |
| R-66–R-69 | Outcome uncertainty, recovery, concurrency and state presentation | Section 18.1 | P3 §§3–5, §14; P4 §§7–8 | Fault injection, retry/reconciliation and stale-version tests |
| R-70–R-75 | Notifications and communications | Section 18.2 | P2 DB-19/DB-26; P3 §13; P4 UX-13 | Recipient, event atomicity, deduplication, retry and access revalidation tests |
| R-76–R-82 | Data ownership, export and deletion | Section 18.3 | P2 DB-13/DB-16/DB-25; P3 §12; P4 ATHLETE-06/11 | Ownership/RLS, export scope, deletion propagation and restore tests |
| R-83–R-90 | Statistics and progress | Section 18.4 | P2 DB-17; P3 §12; P4 ATHLETE-09/COACH-08 | Deterministic calculations, revisions/voids, units and authorization tests |
| R-91–R-98 | Navigation, dashboards, search and accessibility | Section 18.5 | P4 §§2–5, §13; P3 §12 | Capability switching, route/deep-link authz, search isolation and accessibility tests |
| R-99–R-106 | Exercise catalog and historical exercise identity | Section 18.6 | P2 DB-12/DB-24; P3 §12; P4 §§4,13 | Stable IDs, custom ownership, snapshot completeness and archive tests |
| R-107–R-117 | Workout prescription and publication validation | Section 18.7 | P2 §§5, DB-06/DB-12/DB-24; P3 §§2,5,12; P4 COACH-04 | Codec fixtures, no-loss snapshot mapping, validation and immutable version tests |
| R-118–R-127 | Planning, calendar and scheduling | Section 18.8 | P2 DB-18; P3 §12; P4 ATHLETE-10 | Date-only/timezone, snapshot schedule, personal schedule isolation and no auto-execution tests |
| R-128–R-140 | Goals, proposals, measurements and progress | Section 18.9 | P2 DB-14/DB-15; P3 §12; P4 COACH-06/07, ATHLETE-07/08 | Goal transitions/proposals, measurement units/provenance, revisions and voiding tests |
| R-141–R-150 | Preferences and account-level experience | Section 18.10 | P3 profile/preferences contract; P4 workspace/profile design | Cross-device preference behavior and account isolation tests |
| R-151–R-162 | Error handling, support and recovery | Section 18.11 | P3 §§4,14; P4 §7 | Typed error mapping, outcome-unknown and safe retry tests |
| R-163–R-178 | Quality, test strategy and release | Section 18.12 | P2 §10; P3 §15; P4 §15; P5 §5 | Unit, integration, RLS, concurrency, migration, E2E and regression suites |
| R-179–R-190 | Performance, scalability and observability | Section 18.13 | P2 DB-17/DB-26; P3 §7; P5 §§5–6 | Query plans, pagination, latency metrics, alert and capacity tests |
| R-191–R-201 | Availability, backup and disaster recovery | Section 18.14 | P2 DB-16/DB-25; P3 §7/§12; P5 §6 | Restore rehearsal, deletion reapplication, media integrity and incident exercises |
| R-202–R-220 | Architecture, integrations and technical boundaries | Section 18.15 | P2 §§1–8; P3 §§1–9; P4 §§1–10; P5 §7 | Contract, security, compatibility, provider and architecture review |
| R-221–R-223 | Commercial model and billing | Section 18.16 | Product baseline; explicit MVP non-dependency | Verify Coach/Athlete core flow has no billing prerequisite; future billing excluded |
| R-224–R-233 | MVP scope, sequencing, acceptance and traceability | Section 18.17 | Roadmap P5; P5 §§3–8; all phase artifacts | Full E2E acceptance, dependency review and row-level traceability |

## 3. Known coverage gaps

The following are explicitly not closed by the current artifacts:
1. Individual R-01–R-233 row-level mapping to named user stories, test case IDs and components.
2. Detailed profile field catalogue and preference semantics (R-76–R-78, R-141–R-150).
3. Complete goals/measurement data dictionary and transition catalogue (R-128–R-140).
4. Detailed calendar/personal schedule data contract and timezone/DST examples (R-118–R-127).
5. Export/deletion category matrix and backup restore reapplication procedure (R-79–R-82, R-193–R-199; D-05).
6. Statistics formulas and query boundary examples (R-83–R-90).
7. Exact RPC signatures, pagination contracts and serialized error envelope.
8. Final UI copy, localization keys and detailed screen-to-requirement acceptance criteria.
9. Numeric operational targets and workload assumptions (D-07/D-10).
10. Provider-specific email configuration (D-09).

## 4. Explicit non-goals and deferred items

The product baseline's exclusions remain authoritative, including push/digest/reminders, appointment booking, cross-athlete comparisons/rankings, automatic load recommendations, clinical/diagnostic features, e1RM/normalization, external fitness imports, billing in MVP, social features and multiple simultaneous active Coaches. These must not be added as implementation tasks.

## 5. Verification policy

A design reference is not a passing test. A test scenario is not an executed test. Repository code inspection is not proof of remote Supabase parity. A phase may be marked complete only when its exit criteria and evidence requirements are satisfied, or when remaining external gates are clearly classified and accepted as blockers to implementation/release.
