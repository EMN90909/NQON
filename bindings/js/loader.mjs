// SPDX-License-Identifier: Apache-2.0
import { readFile } from 'node:fs/promises'
import { fileURLToPath } from 'node:url'
import { parse } from './index.mjs'

export async function load(url, context, nextLoad) {
  if (url.endsWith('.nqon')) {
    const filePath = url.startsWith('file://') ? fileURLToPath(url) : url
    const text = await readFile(filePath, 'utf8')
    const data = parse(text, { source: filePath })
    return {
      format: 'module',
      shortCircuit: true,
      source: `export default ${JSON.stringify(data)};\n`
    }
  }
  return nextLoad(url, context)
}
