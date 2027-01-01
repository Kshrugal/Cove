#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p .build/modules
swiftc -module-cache-path .build/modules Model.swift Organize.swift Tests.swift -o .build/tests
.build/tests "$@"
