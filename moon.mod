// Learn more about moon.mod configuration:
// https://docs.moonbitlang.com/en/latest/toolchain/moon/module.html
//
// To add a dependency, run this command in your terminal:
//   moon add moonbitlang/x
//
// Or manually declare it in `import`, for example:
// import {
//   "moonbitlang/x@0.4.6",
// }

name = "walkzzz/opforge"

version = "0.1.10"

readme = "README.mbt.md"

repository = "https://github.com/walkzzz/OpForge"

license = "Apache-2.0"

keywords = [ "moonbit", "data-processing", "operator", "fullstack" ]

preferred_target = "native"

supported_targets = "+wasm+wasm-gc+js+native"

description = "General heterogeneous data processing operator library and orchestration platform"

import {
  "moonbit-community/rabbita@0.18.0",
}
