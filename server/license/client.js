const jwt = require("jsonwebtoken");
const dayjs = require("dayjs");
const { randomUUID } = require("crypto");
const { log } = require("../../src/util");
const { Settings } = require("../settings");

// Shipped in the release, rotate by generating a new pair and shipping the
// new public key with a transition window (CM-Eng-5) - never fetched at
// runtime, so an already-deployed self-hosted instance never has to trust a
// key it just downloaded.
const PUBLIC_KEY = `-----BEGIN PUBLIC KEY-----
MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEA1ra4wHsWHhJCAncFn/pJ
jIJ4/Q+sBjWYGFagLgKuzKjQdL9FFyGrN1EhSKXD5AnnNGVRWIf8qr39tRohxUFP
WwXrWFX1Ldi7OojFKaqEA3m6MiixmtKbFZEq2XhzoSNgH6Bsrn9abkEmhVVRz0XK
kmmTVxEL6QQuI4M1HyJP+mWqU8vh8v+oLz2e7CVH+XFaIK92WcFHhU9YoiOpNWCm
Liz7CaylImzvX5/dh6+3hcuhslupkgd2Ds8MGy/dkMMB0/LjwBLvCOosmVGd4HC1
oO6DUVsD8hL5i+VqXEtESjurBnbloIWJHZ7w7QkIbYH+s2+BYaikdzUr4NjRbS4G
wQIDAQAB
-----END PUBLIC KEY-----
`;

const GRACE_DAYS = 14;
const CHECK_IN_INTERVAL_MS = 6 * 60 * 60 * 1000; // 6h - well inside the 24h token TTL
const DEFAULT_LICENSE_SERVER_URL = "https://zmonitor.zennialhub.tech/licenses";

let checkInTimer = null;

/**
 * Compute license state from cached claims and current time.
 * @param {?object} claims Decoded+verified token claims, or null if none cached yet
 * @param {Date} now Injectable for tests; defaults to the current time
 * @returns {"VALID"|"GRACE_PERIOD"|"SOFT_LOCKED"} Current license state
 */
function computeState(claims, now = new Date()) {
    if (!claims || claims.killSwitchActive || !claims.paidThroughDate) {
        return "VALID";
    }
    const daysSince = dayjs(now).diff(dayjs(claims.paidThroughDate), "day", true);
    if (daysSince <= 0) {
        return "VALID";
    }
    if (daysSince <= GRACE_DAYS) {
        return "GRACE_PERIOD";
    }
    return "SOFT_LOCKED";
}

/**
 * This install's stable ID, created on first use and stored in settings.
 * @returns {Promise<string>} Install UUID
 */
async function getOrCreateInstallId() {
    let installId = await Settings.get("licenseInstallId");
    if (!installId) {
        installId = randomUUID();
        await Settings.set("licenseInstallId", installId, "general");
    }
    return installId;
}

/**
 * Send one check-in ping to the license server and verify the RS256 response.
 * Fails open on any network/server error so monitoring is never disrupted.
 * @returns {Promise<void>}
 */
async function checkIn() {
    const url = process.env.ZMONITOR_LICENSE_SERVER_URL || DEFAULT_LICENSE_SERVER_URL;
    if (url === "off") {
        return;
    }

    try {
        const installId = await getOrCreateInstallId();
        const res = await fetch(`${url.replace(/\/$/, "")}/check-in`, {
            method: "POST",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify({ installId }),
            signal: AbortSignal.timeout(10_000),
        });
        if (!res.ok) {
            throw new Error(`check-in failed: HTTP ${res.status}`);
        }
        const { token } = await res.json();
        const claims = jwt.verify(token, PUBLIC_KEY, { algorithms: [ "RS256" ] });
        await Settings.set("licenseClaims", claims, "general");
        await Settings.set("licenseLastCheckinOk", dayjs().toISOString(), "general");
    } catch (err) {
        log.warn("license", `Check-in failed, using cached state: ${err.message}`);
    }
}

/**
 * Check in immediately on boot, then every CHECK_IN_INTERVAL_MS.
 * @returns {void}
 */
function startCheckInLoop() {
    checkIn();
    checkInTimer = setInterval(checkIn, CHECK_IN_INTERVAL_MS);
}

/**
 * Current cached license status for Settings -> About (never hits the network).
 * @returns {Promise<{state: string, paidThroughDate: ?string}>} Cached license state
 */
async function getStatus() {
    const claims = await Settings.get("licenseClaims");
    return {
        state: computeState(claims),
        paidThroughDate: claims?.paidThroughDate || null,
    };
}

/**
 * Stop the periodic check-in loop.
 * @returns {void}
 */
function stopCheckInLoop() {
    clearInterval(checkInTimer);
}

module.exports = { computeState, checkIn, getStatus, startCheckInLoop, stopCheckInLoop, PUBLIC_KEY };
