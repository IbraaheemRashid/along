#!/usr/bin/env bash
set -euo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
source "$(dirname "$0")/runtime.sh"
"$along_node_bin" --test tests/api/*.test.mjs tests/web/*.test.mjs
python3 tests/ios/test_project_settings.py
mkdir -p .build/ModuleCache
xcrun swiftc -module-cache-path .build/ModuleCache apps/ios/Along/AnalyticsClient.swift tests/ios/AnalyticsTests.swift -o .build/analytics-tests
.build/analytics-tests
xcrun swiftc -D DEBUG -module-cache-path .build/ModuleCache apps/ios/Along/Models.swift apps/ios/Along/WeekSummary.swift apps/ios/Along/DayIdentity.swift apps/ios/Along/PipProgression.swift apps/ios/Along/JournalBackup.swift apps/ios/Along/OnboardingModel.swift apps/ios/Along/SetupModel.swift apps/ios/Along/ProtocolModel.swift apps/ios/Along/JournalMedals.swift apps/ios/Along/VaultModel.swift apps/ios/Along/VaultSamples.swift apps/ios/Along/InjectionSpot.swift apps/ios/Along/JournalStore.swift apps/ios/Along/ProtocolStore.swift apps/ios/Along/VaultStore.swift apps/ios/Along/API.swift apps/ios/Along/CloudSync.swift apps/ios/Along/AccountJournals.swift apps/ios/Along/ProtocolReminders.swift apps/ios/Along/ReminderModel.swift tests/ios/AccountSyncTests.swift tests/ios/CoreTests.swift -o .build/core-tests
.build/core-tests
xcrun swiftc -D DEBUG -module-cache-path .build/ModuleCache apps/ios/Along/Models.swift apps/ios/Along/WeekSummary.swift apps/ios/Along/DayIdentity.swift apps/ios/Along/PipProgression.swift apps/ios/Along/JournalBackup.swift apps/ios/Along/OnboardingModel.swift apps/ios/Along/SetupModel.swift apps/ios/Along/ProtocolModel.swift apps/ios/Along/JournalMedals.swift apps/ios/Along/VaultModel.swift apps/ios/Along/VaultSamples.swift apps/ios/Along/InjectionSpot.swift apps/ios/Along/JournalStore.swift apps/ios/Along/ProtocolStore.swift apps/ios/Along/VaultStore.swift apps/ios/Along/API.swift apps/ios/Along/CloudSync.swift apps/ios/Along/AccountJournals.swift apps/ios/Along/ProtocolReminders.swift apps/ios/Along/ReminderModel.swift tests/ios/VaultTests.swift -o .build/vault-tests
.build/vault-tests
xcrun swiftc -D DEBUG -module-cache-path .build/ModuleCache apps/ios/Along/Models.swift apps/ios/Along/DayIdentity.swift apps/ios/Along/PipProgression.swift apps/ios/Along/JournalBackup.swift apps/ios/Along/OnboardingModel.swift apps/ios/Along/SetupModel.swift apps/ios/Along/ProtocolModel.swift apps/ios/Along/JournalMedals.swift apps/ios/Along/VaultModel.swift apps/ios/Along/VaultSamples.swift apps/ios/Along/InjectionSpot.swift apps/ios/Along/HealthModel.swift apps/ios/Along/SyringeSample.swift apps/ios/Along/AskTopic.swift apps/ios/Along/AskService.swift tests/ios/ProtocolTests.swift -o .build/protocol-tests
.build/protocol-tests
bash scripts/check-billing.sh
bash scripts/check-reminders.sh
bash scripts/check-backup.sh
if [[ -f apps/web/node_modules/vite/bin/vite.js ]]; then
  (cd apps/web && "$along_node_bin" node_modules/vite/bin/vite.js build)
else
  echo "Web build skipped: install the locked apps/web dependencies first."
fi
