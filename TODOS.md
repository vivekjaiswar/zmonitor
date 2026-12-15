# TODOS

## P3 — Fleet Admin portal (multi-tenant view of all client installs)

**What:** A real portal showing every ZennialHub client install in one place — replacing the current workaround of adding each client as one more monitor on the admin's own ZMonitor instance.

**Why:** This keeps resurfacing without ever being scheduled. First raised 2026-07-30 (per project memory) with manual GUI steps given as an interim answer; resurfaced again during the 2026-08-05 eng review when an assumption that this portal already existed turned out to be false — verified directly, nothing exists under `/opt/zennial` beyond the three single-tenant docker-compose deployments (`zmonitor-admin`, `zmonitor-data`, `zmonitor-prod`).

**Context:** Declined as a side effect of earlier billing work to avoid expanding scope; ZMonitor now stays MIT open source with no licence check (PR #10). This TODO is the standalone multi-tenant portal, for whenever it's prioritized on its own.

**Effort estimate:** L (human: ~2-4 wks) → with CC+gstack: ~3-5 days

**Priority:** P3

**Depends on / blocked by:** Nothing.
