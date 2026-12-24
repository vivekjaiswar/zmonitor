<template>
    <div class="d-flex justify-content-center align-items-center">
        <div class="logo d-flex flex-column justify-content-center align-items-center">
            <object class="my-4" width="200" height="200" src="/icon.png" />
            <div class="fs-4 fw-bold">ZMonitor</div>
            <div>{{ $t("versionIs", { version: $root.info.version }) }}</div>
            <div class="frontend-version">{{ $t("frontendVersionIs", { version: $root.frontendVersion }) }}</div>
            <div v-if="licenseLabel" class="mt-2">License: <strong>{{ licenseLabel }}</strong></div>

            <div v-if="!$root.isFrontendBackendVersionMatched" class="alert alert-warning mt-4" role="alert">
                ⚠️ {{ $t("Frontend Version do not match backend version!") }}
            </div>

            <div class="mt-1">
                <div class="form-check">
                    <label>
                        <input v-model="settings.checkUpdate" type="checkbox" @change="saveSettings()" />
                        {{ $t("Show update if available") }}
                    </label>
                </div>

                <div class="form-check">
                    <label>
                        <input
                            v-model="settings.checkBeta"
                            type="checkbox"
                            :disabled="!settings.checkUpdate"
                            @change="saveSettings()"
                        />
                        {{ $t("Also check beta release") }}
                    </label>
                </div>
            </div>
        </div>
    </div>
</template>

<script>
export default {
    computed: {
        settings() {
            return this.$parent.$parent.$parent.settings;
        },
        saveSettings() {
            return this.$parent.$parent.$parent.saveSettings;
        },
        settingsLoaded() {
            return this.$parent.$parent.$parent.settingsLoaded;
        },
        licenseLabel() {
            const lic = this.$root.info?.license;
            if (!lic) {
                return "";
            }
            const date = lic.paidThroughDate?.slice(0, 10);
            if (date?.startsWith("9999-")) {
                return "Lifetime (Perpetual)";
            }
            if (!date) {
                return "Trial";
            }
            if (lic.state === "GRACE_PERIOD") {
                return `Grace period (ended ${date})`;
            }
            if (lic.state === "SOFT_LOCKED") {
                return `Expired (${date})`;
            }
            return `Valid until ${date}`;
        },
    },

    watch: {},
};
</script>

<style lang="scss" scoped>
.logo {
    margin: 4em 1em;
}

.update-link {
    font-size: 0.8em;
}

.frontend-version {
    font-size: 0.9em;
    color: #cccccc;

    .dark & {
        color: #333333;
    }
}
</style>
