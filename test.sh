#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p .build/modules
swiftc -module-cache-path "${CLANG_MODULE_CACHE_PATH:-.build/modules}" Model.swift Organize.swift Tests.swift -o .build/tests
.build/tests "$@"
