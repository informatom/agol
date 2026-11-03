// Runs the browser smoke tests against a running agol server.
//
//   node test/browser/run.mjs [base-url] [out-dir]
//
// Usually started by `mix test.browser`, which also starts the server.
// Screenshots go to out-dir (default tmp/browser).

import {mkdirSync} from "node:fs"
import * as screensaver from "./screensaver.mjs"
import * as five from "./five_in_a_row.mjs"

const base = process.argv[2] || "http://localhost:4123"
const out = process.argv[3] || "tmp/browser"
mkdirSync(out, {recursive: true})

let failed = 0
for (const test of [screensaver, five]) {
  const start = Date.now()
  try {
    await test.run({base, out})
    console.log(`  ok    ${test.name} (${((Date.now() - start) / 1000).toFixed(1)} s)`)
  } catch (error) {
    failed++
    console.log(`  FAIL  ${test.name}: ${error.message}`)
  }
}

console.log(failed ? `\n${failed} browser test(s) failed. Screenshots: ${out}` : `\nAll browser tests passed. Screenshots: ${out}`)
process.exit(failed ? 1 : 0)
