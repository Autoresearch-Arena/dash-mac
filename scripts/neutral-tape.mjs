// Author: Claude Opus 5.6 High
// Date: 23-December-2026
// PURPOSE: Maintainer only. Gives the Tape examples made-up names and Discord numbers, in the temporary copy of the
//          website's source that scripts/build-engine.sh bundles. The real values are found by field name, never written
//          here and never printed. They go to a file in the same temporary folder, one per line, so that build-engine.sh
//          can check that none is left in the bundle.
//          Usage: node neutral-tape.mjs <copy of the website> <file for the real values>
// SRP/DRY check: Pass - values only; the examples themselves stay in MarkSite's dash-openclaw.ts.
import { createHash } from 'node:crypto';
import { readFileSync, readdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';

const [root, realValuesFile] = process.argv.slice(2);
const presetsFile = join(root, 'client/src/lib/dash/dash-openclaw.ts');
const source = readFileSync(presetsFile, 'utf8');
const start = source.indexOf('export const OPENCLAW_PRESETS');
const end = source.indexOf('\n];', start);
if (start < 0 || end < 0) throw new Error('The Tape examples are not where they used to be.');
const presets = source.slice(start, end);

/** The value of every field with this name, in order. */
const values = (text, field) => [...text.matchAll(new RegExp(`\\b${field}: '([^']*)'`, 'g'))].map((match) => match[1]);
const DISCORD_EPOCH_MS = 1420070400000;
const HOUR_MS = 3600_000;

/** A Discord number made on this date. The rest of it is fixed noise, so every build gives the same one. */
function snowflake(ms, name) {
  const noise = createHash('sha256').update(`swan singer ${name}`).digest().readUInt32BE(0);
  return ((BigInt(ms - DISCORD_EPOCH_MS + (noise % 60_000)) << 22n) | BigInt(noise >>> 10)).toString();
}

const numbers = new Map();
// Look-alikes are made from the number they resemble, and an answered message is dated just before its conversation.
const pairs = [];
for (const config of presets.split(/\bconfig: \{/).slice(1)) {
  const [channel, sibling, bot, role] = ['channelId', 'siblingChannelId', 'botUserId', 'botRoleId'].map((field) => values(config, field)[0]);
  if (sibling) pairs.push([channel, sibling]);
  if (role) pairs.push([bot, role]);
  const [message] = values(config, 'replyToMessageId');
  if (message) numbers.set(message, snowflake(Date.parse(values(config, 'baseTimestampIso')[0]) - 1.4 * HOUR_MS, 'message'));
}
const lookalikes = new Set(pairs.map(([, lookalike]) => lookalike));
const plain = [...new Set(['channelId', 'guildId', 'senderId', 'botUserId'].flatMap((field) => values(presets, field)))]
  .filter((value) => !lookalikes.has(value)).sort((a, b) => (BigInt(a) < BigInt(b) ? -1 : 1));
// Oldest first, so the made-up ones sort like the real ones. Numbers from before the summer of 2022 have 18 digits.
plain.forEach((value, index) => {
  const first = Date.parse(value.length === 18 ? '2019-05-14T17:20:00Z' : '2025-09-02T09:40:00Z');
  numbers.set(value, snowflake(first + index * 541 * HOUR_MS, `number ${index}`));
});
for (const [value, lookalike] of pairs) {
  // The same digits differ by the same amount, moved to where the difference fits between 0 and 9.
  const [made, twin] = [[...numbers.get(value)], [...numbers.get(value)]];
  for (let at = 0; at < made.length; at += 1) {
    const difference = Number(lookalike[at]) - Number(value[at]);
    if (difference === 0) continue;
    const low = Math.floor((9 - Math.abs(difference)) / 2);
    made[at] = String(difference > 0 ? low : low - difference);
    twin[at] = String(Number(made[at]) + difference);
  }
  numbers.set(value, made.join(''));
  numbers.set(lookalike, twin.join(''));
}

const inOrder = (list) => [...list].sort((a, b) => (BigInt(a) < BigInt(b) ? -1 : 1));
if (inOrder(numbers.keys()).map((value) => numbers.get(value)).join() !== inOrder(numbers.values()).join()
  || [...numbers].some(([real, made]) => real.length !== made.length) || new Set(numbers.values()).size !== numbers.size) {
  throw new Error('The made-up numbers do not sort or look like the real ones.');
}

// The first example is the owner's own: his bot, his first name and his username. The other names are already made up.
const [bot, owner, username] = ['botName', 'senderName', 'senderUsername'].map((field) => values(presets, field)[0]);
if (!bot || !owner || !username || numbers.size === 0) throw new Error('The Tape examples have no names or numbers to replace.');
const names = new Map([[bot, 'Otter'], [owner, 'Sam']]);

const swapNumbers = (text) => text.replace(/\d+/g, (run) => numbers.get(run) ?? run);
const swapWords = (text, words) => text.replace(/\w+/g, (word) => words.get(word) ?? word);
// A first name can be an ordinary word elsewhere, so names change in the examples only.
const neutral = swapWords(presets, names);
const left = swapNumbers(neutral).match(/\d{17,20}/g).filter((run) => ![...numbers.values()].includes(run));
if (left.length > 0) throw new Error(`${left.length} long number(s) in the Tape examples are in no known field.`);
writeFileSync(presetsFile, source.slice(0, start) + neutral + source.slice(end));
for (const folder of ['client/src/lib/dash', 'client/src/components/dash']) {
  for (const name of readdirSync(join(root, folder), { recursive: true }).filter((file) => /\.tsx?$/.test(file))) {
    const file = join(root, folder, name);
    const text = readFileSync(file, 'utf8');
    const changed = swapWords(swapNumbers(text), new Map([[username, 'sam_ops']]));
    if (changed !== text) writeFileSync(file, changed);
  }
}
// The website now carries these same made-up values itself. One that comes out as it went in is made up already, not real.
const real = [...numbers, ...names, [username, 'sam_ops']].filter(([before, after]) => before !== after).map(([before]) => before);
// No line at all when there is nothing to look for: an empty line would match every line of the bundle.
writeFileSync(realValuesFile, real.map((value) => `${value}\n`).join(''));
console.log(`tape examples: ${real.length} of ${numbers.size + names.size + 1} names and numbers needed a made-up one`);
