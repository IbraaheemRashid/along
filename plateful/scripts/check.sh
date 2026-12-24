#!/usr/bin/env bash
set -euo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
source "$(dirname "$0")/runtime.sh"
"$along_node_bin" --test tests/api/*.test.mjs tests/web/*.test.mjs
python3 tests/ios/test_project_settings.py
mkdir -p .build/ModuleCache
xcrun swiftc -module-cache-path .build/ModuleCache apps/ios/Along/AnalyticsClient.swift tests/ios/AnalyticsTests.swift -o .build/analytics-tests
.build/analytics-tests
# Keep the journal types identical across suites as the saved schema evolves.
domain=(
  apps/ios/Along/{Models,JournalInsights,DayIdentity,PipProgression,JournalBackup}.swift
  apps/ios/Along/{OnboardingModel,SetupModel,ProtocolModel,JournalMedals,VaultModel,VaultSamples,InjectionSpot}.swift
)
store_sources=(
  "${domain[@]}" apps/ios/Along/{WeekSummary,JournalStore,InsightStore,ProtocolStore,VaultStore}.swift
  apps/ios/Along/{API,CloudSync,AccountJournals,ProtocolReminders,ReminderModel}.swift
)
compile_and_run() {
  local executable=".build/$1-tests"
  shift
  xcrun swiftc -D DEBUG -module-cache-path .build/ModuleCache "$@" -o "$executable"
  "$executable"
}
compile_and_run core "${store_sources[@]}" tests/ios/{AccountSyncTests,CoreTests}.swift
compile_and_run vault "${store_sources[@]}" tests/ios/VaultTests.swift
compile_and_run protocol "${domain[@]}" apps/ios/Along/{HealthModel,SyringeSample,AskTopic,AskService}.swift tests/ios/ProtocolTests.swift
compile_and_run widget "${store_sources[@]}" apps/ios/Along/{WidgetSnapshot,SpokenPlan}.swift tests/ios/WidgetTests.swift
compile_and_run transfer "${domain[@]}" apps/ios/Along/TrackerTransfer.swift tests/ios/TransferTests.swift
bash scripts/check-billing.sh
bash scripts/check-reminders.sh
bash scripts/check-backup.sh
if [[ -f apps/web/node_modules/vite/bin/vite.js ]]; then
  (cd apps/web && "$along_node_bin" node_modules/vite/bin/vite.js build)
else
  echo "Web build skipped: install the locked apps/web dependencies first."
fi
