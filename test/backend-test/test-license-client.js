const { describe, test } = require("node:test");
const assert = require("node:assert");
const { computeState } = require("../../server/license/client");

describe("License client - computeState()", () => {
    test("no claims yet (fresh install) is VALID", () => {
        assert.strictEqual(computeState(null), "VALID");
    });

    test("kill-switch forces VALID regardless of paidThroughDate", () => {
        assert.strictEqual(computeState({ killSwitchActive: true, paidThroughDate: "2020-01-01" }), "VALID");
    });

    test("no paidThroughDate is VALID/trial", () => {
        assert.strictEqual(computeState({ paidThroughDate: null }), "VALID");
    });

    test("paidThroughDate in the future is VALID", () => {
        assert.strictEqual(computeState({ paidThroughDate: "2099-01-01" }), "VALID");
    });

    test("14 days past paidThroughDate is still GRACE_PERIOD", () => {
        const now = new Date("2026-01-15T00:00:00Z");
        assert.strictEqual(computeState({ paidThroughDate: "2026-01-01T00:00:00Z" }, now), "GRACE_PERIOD");
    });

    test("past the 14-day grace window is SOFT_LOCKED", () => {
        const now = new Date("2026-01-16T00:00:01Z");
        assert.strictEqual(computeState({ paidThroughDate: "2026-01-01T00:00:00Z" }, now), "SOFT_LOCKED");
    });
});
