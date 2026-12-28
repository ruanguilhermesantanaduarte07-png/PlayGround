#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$PROJECT_DIR"
: "${CAPTURE_URL:?Set CAPTURE_URL to the exact preview URL}"
: "${CAPTURE_DIR:?Set CAPTURE_DIR to the evidence output directory}"
: "${RUNTIME_DIR:?RUNTIME_DIR must point to the installed runtime scripts}"

/usr/bin/time -p mkdir -p "$CAPTURE_DIR"
/usr/bin/time -p env CAPTURE_URL="$CAPTURE_URL" CAPTURE_DIR="$CAPTURE_DIR" RUNTIME_DIR="$RUNTIME_DIR" node --input-type=module <<'NODE'
import { createRequire } from 'node:module'
import { readFileSync, mkdirSync } from 'node:fs'
import { join } from 'node:path'

const runtime = join(process.env.HOME, '.local/share/omgithub-playwright')
const require = createRequire(join(runtime, 'package.json'))
const { chromium } = require('playwright')
const config = JSON.parse(readFileSync(join(runtime, process.platform === 'darwin' ? 'metal.json' : 'linux.json'), 'utf8'))
if (process.platform === 'linux') process.env.DISPLAY ||= ':' + readFileSync(join(runtime, 'display'), 'utf8').trim()
const url = process.env.CAPTURE_URL
const output = process.env.CAPTURE_DIR
mkdirSync(output, { recursive: true })
let browser
let exitCode = 0
const fail = (message, code) => { console.error(message); exitCode = code }
try {
  browser = await chromium.launch({ ...config.browser.launchOptions, timeout: 30000 })
    .catch(error => { error.exitCode = 75; throw error })
  for (const [name, width, height] of [['desktop', 1440, 900], ['mobile', 390, 844]]) {
    const page = await browser.newPage({ viewport: { width, height } })
    page.setDefaultTimeout(25000)
    const defects = []
    page.on('pageerror', error => defects.push(error.message))
    page.on('response', response => {
      if (response.status() >= 400 && new URL(response.url()).origin === new URL(url).origin)
        defects.push(`HTTP ${response.status()}: ${response.url()}`)
    })
    let response
    try { response = await page.goto(url, { waitUntil: 'load', timeout: 45000 }) }
    catch (error) { error.exitCode = 75; throw error }
    if (!response?.ok()) {
      const status = response?.status()
      const temporary = !response || [408, 429, 500, 502, 503, 504].includes(status)
      throw Object.assign(new Error(`HTTP ${status ?? 'navigation failure'} loading ${url}`), { exitCode: temporary ? 75 : 1 })
    }
    await page.locator('#game canvas').waitFor({ state: 'visible' })
    await page.locator('#go').click()
    await page.waitForFunction(() => document.querySelector('#start')?.classList.contains('hidden'), { timeout: 9000 })
    await page.waitForFunction(() => !document.querySelector('#countdown')?.classList.contains('hidden'), { timeout: 2000 })
    await page.waitForFunction(() => document.querySelector('#countdown')?.classList.contains('hidden'), { timeout: 6000 })
    await page.waitForFunction(() => document.fonts.status === 'loaded')
    await page.waitForTimeout(500)
    await page.screenshot({ path: join(output, `final-${name}.png`), timeout: 30000 })
    await page.close()
    if (defects.length) throw Object.assign(new Error(`${name} view rendering errors: ${defects.join('; ')}`), { exitCode: 1 })
    console.log(`Captured rendered ${name} gameplay at ${width}x${height}`)
  }
} catch (error) {
  fail(error?.stack || String(error), error?.exitCode || 1)
} finally {
  if (browser) {
    try { await browser.close() }
    catch (error) { fail(`Could not close capture browser: ${error.message}`, 75) }
  }
}
process.exitCode = exitCode
NODE
