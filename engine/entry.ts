// Author: Claude Opus 5.6 Low
// Date: 22-December-2026
// PURPOSE: The narrow door between the Mac app and DASH. Exposes globalThis.DashEngine with functions that
//          take and return JSON text, so Swift never handles JavaScript objects. "@dash" is resolved by
//          scripts/build-engine.sh to a fresh copy of MarkSite's client/src/lib/dash (DASH's only home).
//          Encode only, matching the website.
// SRP/DRY check: Pass - reuses DASH's own registry, search, chain, availability, tag and transcript (Tape) modules unchanged.
import { ALL_TRANSFORMS, DASH_GROUP_ORDER, transformMatches } from '@dash/dash-registry';
import { runChain, serializeChain, type ChainStep } from '@dash/dash-chain';
import { availableTransformIds } from '@dash/dash-availability';
import { REASONING_TAGS, REASONING_TAG_GROUPS, appendTag } from '@dash/dash-reasoning-tags';

import {
  OPENCLAW_DIALECTS, OPENCLAW_PRESETS, buildOpenClawTranscript, makeDiscordSnowflake, makeNearCollisionSnowflake,
  parseTapeCards, type OpenClawTranscriptConfig,
} from '@dash/dash-openclaw';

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
