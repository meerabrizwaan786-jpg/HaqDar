// Saves the Claude API key in functions/.env on this computer. Other settings in the file stay as they are.
'use strict';
const fs = require('node:fs');
const path = require('node:path');
const readline = require('node:readline/promises');
const file = path.join(__dirname, '..', '.env');

function withKey(text, key) {
  const lines = text.split(/\r?\n/).filter((l) => !/^\s*ANTHROPIC_API_KEY\s*=/.test(l));
  while (lines.length && !lines[lines.length - 1].trim()) lines.pop();
  return [...lines, `ANTHROPIC_API_KEY=${key}`, ''].join('\n');
}
async function main() {
  const rl = readline.createInterface({ input: process.stdin, output: process.stdout });
  const key = (await rl.question('Paste your Claude API key (right-click to paste) and press Enter: ')).trim();
  rl.close();
  if (!/^sk-ant-[\w-]{20,}$/.test(key)) { console.error('This does not look like a Claude API key. It starts with "sk-ant-". Nothing was saved.'); process.exit(1); }
  fs.writeFileSync(file, withKey(fs.existsSync(file) ? fs.readFileSync(file, 'utf8') : '', key), { mode: 0o600 });
  console.log('Saved on this computer only.');
}
if (require.main === module) main();
module.exports = { withKey };
