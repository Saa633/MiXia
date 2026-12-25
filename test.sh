#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build
swiftc -swift-version 6 Sources/Vault.swift Tests/VaultTests.swift -o build/test-storage
build/test-storage
swiftc -swift-version 6 Sources/Vault.swift Tests/KeyTests.swift -o build/test-keys
build/test-keys
swiftc -swift-version 6 Sources/Vault.swift Sources/Skin.swift Sources/TouchID.swift Sources/Session.swift Sources/Trial.swift Tests/SessionTests.swift -o build/test-session
build/test-session
swiftc -swift-version 6 Sources/Vault.swift Sources/Skin.swift Sources/TouchID.swift Sources/Session.swift Sources/Trial.swift Tests/RecoveryTests.swift -o build/test-recovery
build/test-recovery
swiftc -swift-version 6 Sources/Vault.swift Sources/Skin.swift Sources/TouchID.swift Sources/Session.swift Sources/Trial.swift Sources/Providers.swift Tests/ModelTests.swift -o build/test-models
build/test-models
swiftc -swift-version 6 Sources/Vault.swift Sources/Skin.swift Sources/TouchID.swift Sources/Session.swift Sources/Trial.swift Tests/TouchIDTests.swift -o build/test-touchid
build/test-touchid
swiftc -swift-version 6 Sources/{Vault,Skin,Trial,TouchID,Session,BackupShelf}.swift Tests/HardeningTests.swift -o build/test-hardening
build/test-hardening
bash Tools/preview.sh -D FORMS
