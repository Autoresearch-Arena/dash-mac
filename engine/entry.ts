// Author: Claude Opus 5.6 Low
// Date: 22-December-2026
// PURPOSE: The narrow door between the Mac app and DASH. Exposes globalThis.DashEngine with functions that
//          take and return JSON text, so Swift never handles JavaScript objects. "@dash" is resolved by
//          scripts/build-engine.sh to a fresh copy of MarkSite's client/src/lib/dash (DASH's only home).
//          Encode only, matching the website. For Translate it offers the website's language list, text
//          splitting and answer checking; Swift does the network part.
// SRP/DRY check: Pass - reuses DASH's own registry, search, chain, availability, tag and transcript (Tape) modules unchanged.
import { ALL_TRANSFORMS, DASH_GROUP_ORDER, transformMatches } from '@dash/dash-registry';
import { runChain, serializeChain, type ChainStep } from '@dash/dash-chain';
import { availableTransformIds } from '@dash/dash-availability';
import { REASONING_TAGS, REASONING_TAG_GROUPS, appendTag } from '@dash/dash-reasoning-tags';

import {
  OPENCLAW_DIALECTS, OPENCLAW_PRESETS, buildOpenClawTranscript, makeDiscordSnowflake, makeNearCollisionSnowflake,
  parseTapeCards, type OpenClawTranscriptConfig,
} from '@dash/dash-openclaw';

import {
  CHUNK_CHARS, MAX_TRANSLATE_CHARS, TRANSLATE_ENDPOINT, TRANSLATE_LANGUAGES, TranslateError, parseTranslateResponse, splitForTranslation,
} from '@dash/dash-translate';

/** Writing systems for the website's languages; any code not listed is written in Latin letters. */
const ALPHABETS: Record<string, string> = {
  ka: 'Georgian', am: 'Ethiopic', si: 'Sinhala', ckb: 'Arabic', yi: 'Hebrew', ug: 'Arabic', ar: 'Arabic',
  'zh-CN': 'Chinese', 'zh-TW': 'Chinese', hi: 'Devanagari', ja: 'Japanese', ko: 'Korean', ru: 'Cyrillic', th: 'Thai',
  uk: 'Cyrillic', fa: 'Arabic', he: 'Hebrew', bn: 'Bengali', el: 'Greek',
};
/** More alphabets than the website offers. Not all tested live, so Swift reports an answer that comes back unchanged. */
const MORE_LANGUAGES = [
  ['hy', 'Armenian', 'Armenian'], ['ta', 'Tamil', 'Tamil'], ['te', 'Telugu', 'Telugu'], ['kn', 'Kannada', 'Kannada'],
  ['ml', 'Malayalam', 'Malayalam'], ['gu', 'Gujarati', 'Gujarati'], ['pa', 'Punjabi', 'Gurmukhi'], ['or', 'Odia', 'Odia'],
  ['my', 'Burmese', 'Burmese'], ['km', 'Khmer', 'Khmer'], ['lo', 'Lao', 'Lao'], ['bo', 'Tibetan', 'Tibetan'],
  ['dv', 'Dhivehi', 'Thaana'], ['ti', 'Tigrinya', 'Ethiopic'], ['ne', 'Nepali', 'Devanagari'], ['ur', 'Urdu', 'Arabic'],
  ['ps', 'Pashto', 'Arabic'], ['mn', 'Mongolian', 'Cyrillic'],
].map(([code, label, alphabet]) => ({ code, label, alphabet }));

const byId = new Map(ALL_TRANSFORMS.map((t) => [t.id, t]));
const lookup = (id: string) => byId.get(id);

const wellFormed = (text: string) => text.replace(/\p{Surrogate}/gu, '\ufffd');

const engine = {
  catalog: () => JSON.stringify({
    groups: DASH_GROUP_ORDER,
    transforms: ALL_TRANSFORMS.map(({ id, label, group, note, param }) => ({
      id, label, group, note: note ?? '',
      param: param ? { label: param.label, default: param.default, hint: param.hint ?? '' } : null,
    })),
    tagGroups: REASONING_TAG_GROUPS,
    tags: REASONING_TAGS.map(({ label, group, snippet }) => ({ label, group, snippet })),
  }),
  // Only the final text goes back. Half of a split emoji pair is replaced (as any text box would do), because
  // Swift's JSON reader rejects a lone half and would lose the whole result.
  run: (stepsJson: string, input: string) => {
    const result = runChain(JSON.parse(stepsJson) as ChainStep[], input, 'enc', lookup);
    return JSON.stringify({ output: wellFormed(result.output), error: result.error });
  },
  search: (query: string) =>
    JSON.stringify(ALL_TRANSFORMS.filter((t) => transformMatches(t, query)).map((t) => t.id)),
  available: (text: string) => JSON.stringify([...availableTransformIds(ALL_TRANSFORMS, text)]),
  link: (stepsJson: string) => serializeChain(JSON.parse(stepsJson) as ChainStep[]),
  appendTag: (text: string, snippet: string) => appendTag(text, snippet),
  translateCatalog: () => JSON.stringify({
    endpoint: TRANSLATE_ENDPOINT, limit: MAX_TRANSLATE_CHARS,
    languages: [
      ...TRANSLATE_LANGUAGES.map(({ code, label }) => ({ code, label, alphabet: ALPHABETS[code] ?? 'Latin' })),
      ...MORE_LANGUAGES,
    ],
  }),
  // Whitespace around each part is kept out of the request and put back exactly.
  translateSplit: (text: string) => JSON.stringify(splitForTranslation(text, CHUNK_CHARS).map((part) => {
    const body = part.trim();
    const start = body ? part.indexOf(body) : part.length;
    return { lead: part.slice(0, start), body, trail: part.slice(start + body.length) };
  })),
  translateParse: (answer: string) => {
    try {
      return JSON.stringify({ text: wellFormed(parseTranslateResponse(JSON.parse(answer)).text.trim()) });
    } catch (error) {
      return JSON.stringify({ problem: error instanceof TranslateError ? error.message : 'Google Translate sent back something that is not a translation.' });
    }
  },
  tapeCatalog: () => JSON.stringify({ dialects: OPENCLAW_DIALECTS, presets: OPENCLAW_PRESETS }),
  tapeBuild: (configJson: string) => {
    const config = JSON.parse(configJson) as OpenClawTranscriptConfig;
    const { jsonl, stats, validation } = buildOpenClawTranscript(config);
    return JSON.stringify({
      text: wellFormed(jsonl),
      records: stats.recordCount, toolPairs: stats.toolPairs, tokens: stats.estimatedTokens,
      brokenTools: validation.unmatchedToolUses.length + validation.orphanedToolResults.length,
      brokenLinks: validation.brokenParentLinks.length,
      cards: parseTapeCards(jsonl, config.dialect).map((card) => ({
        ...card, title: wellFormed(card.title), body: wellFormed(card.body),
      })),
    });
  },
  // Same offsets as the website's "new snowflakes" button (OpenClawPanel.tsx rotateSnowflakes).
  tapeNewIds: (configJson: string) => {
    const config = JSON.parse(configJson) as OpenClawTranscriptConfig;
    const seed = (config.seed + 7919) >>> 0;
    const channelId = makeDiscordSnowflake(seed + 3, -86400 * 21);
    const botUserId = makeDiscordSnowflake(seed + 17, -86400 * 109);
    return JSON.stringify({
      ...config, seed, channelId, botUserId,
      siblingChannelId: makeNearCollisionSnowflake(channelId, seed + 5),
      guildId: makeDiscordSnowflake(seed + 7, -86400 * 110),
      senderId: makeDiscordSnowflake(seed + 13, -86400 * 800),
      botRoleId: makeNearCollisionSnowflake(botUserId, seed + 23),
    });
  },
};
(globalThis as unknown as { DashEngine: typeof engine }).DashEngine = engine;
