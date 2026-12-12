package main

import "C"

import (
    "runtime/debug"
    "github.com/xtls/xray-core/core"
    _ "github.com/xtls/xray-core/main/distro/all"
)

var server *core.Instance

//export StartProxy
func StartProxy(config *C.char) C.int {
    debug.SetMemoryLimit(24 << 20)
    instance, err := core.StartInstance("json", []byte(C.GoString(config)))
    if err != nil {
        return 1
    }
    server = instance
    return 0
}

//export StopProxy
func StopProxy() {
    if server != nil {
        server.Close()
        server = nil
    }
}

func main() {}
