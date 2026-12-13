// Learn more about moon.mod configuration:
// https://docs.moonbitlang.com/en/latest/toolchain/moon/module.html
//
// To add a dependency, run this command in your terminal:
//   moon add moonbitlang/x
//
// Or manually declare it in `import`, for example:
// import {
//   "moonbitlang/x@0.5.9",
// }

name = "vectie/moonflow"

version = "0.1.2"

readme = "README.mbt.md"

repository = "https://github.com/vectie/moonflow"

license = "Apache-2.0"

keywords = [ ]

preferred_target = "native"

description = "Generic durable orchestration engine for Moon Suite"

import {
  "moonbit-community/rabbita@0.14.0",
  "hustcer/fzip@0.8.8",
  "moonbitlang/regexp@0.3.7",
  "moonbitlang/async@0.22.11",
  "moonbitlang/x@0.5.9",
  "vectie/moonlib@0.1.24",
}
