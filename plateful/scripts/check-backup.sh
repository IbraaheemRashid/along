#!/usr/bin/env bash
set -euo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
cd "$(dirname "$0")/.."
mkdir -p .build/ModuleCache
backup_sources=(
  apps/ios/Along/{Models,JournalInsights,DayIdentity,OnboardingModel,SetupModel,ProtocolModel,PlusModel}.swift
  apps/ios/Along/{VaultModel,VaultSamples,InjectionSpot,PipProgression,JournalBackup}.swift
)
compile_backup() {
  xcrun swiftc "$@" -module-cache-path .build/ModuleCache "${backup_sources[@]}" tests/ios/BackupTests.swift
}
compile_backup -D DEBUG -o .build/backup-tests-debug
.build/backup-tests-debug
compile_backup -o .build/backup-tests-release
.build/backup-tests-release

xcrun swiftc -D DEBUG -module-cache-path .build/ModuleCache "${backup_sources[@]}" tests/ios/DayIdentityTests.swift -o .build/day-identity-tests
.build/day-identity-tests
