#!/bin/bash
set -euo pipefail
cd Core
go mod init local/bridge
go get github.com/xtls/xray-core@v1.8.24
go mod tidy
gofmt -w main.go
export GOOS=ios GOARCH=arm64 CGO_ENABLED=1
export CC="$(xcrun --sdk iphoneos --find clang)"
export CGO_CFLAGS="-isysroot $(xcrun --sdk iphoneos --show-sdk-path) -arch arm64 -miphoneos-version-min=18.0"
export CGO_LDFLAGS="$CGO_CFLAGS"
go build -trimpath -buildmode=c-archive -o libProxy.a .

