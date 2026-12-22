// Author: Claude Opus 5.6 Low
// Date: 22-December-2026
// PURPOSE: The seventeen everyday DASH transforms, written fresh for this open-source copy from their public
//          definitions (RFC 4648, ITU Morse, the ICAO alphabet, uncontracted braille and so on).
//          scripts/build-engine.sh puts this file in place of MarkSite's dash-transforms.ts, whose version was
//          ported from a project that has no license. Results were compared with the website's on many random inputs.
// SRP/DRY check: Pass - replaces that one module only; every other transform still comes from MarkSite.
import type { DashTransform } from './dash-glyphs';

/** Order the groups appear in, as on the website. */
export const DASH_GROUP_ORDER = [
  'encoders', 'glyphs', 'alphabets', 'ciphers', 'codes', 'stealth', 'wrappers', 'case', 'language games', 'text ops',
];

const utf8 = (text: string) => [...new TextEncoder().encode(text)];
const eachByte = (render: (byte: number) => string, gap: string) => (text: string) => utf8(text).map(render).join(gap);
/** Turns "a.- b-..." into a lookup: the first character of each word is the key, the rest its code. */
const table = (words: string) => new Map(words.split(' ').map((word) => [word[0], word.slice(1)] as const));

const MORSE = table(
  'A.- B-... C-.-. D-.. E. F..-. G--. H.... I.. J.--- K-.- L.-.. M-- N-. O--- P.--. Q--.- R.-. S... T- U..- V...- '
  + 'W.-- X-..- Y-.-- Z--.. 0----- 1.---- 2..--- 3...-- 4....- 5..... 6-.... 7--... 8---.. 9----. '
  + '!-.-.-- ".-..-. &.-... \'.----. (-.--. )-.--.- +.-.-. ,--..-- --....- ..-.-.- /-..-. :---... =-...- ?..--.. @.--.-.',
);
const morse = (text: string) => [...text.toUpperCase()]
  .flatMap((char) => (char === ' ' ? '/' : MORSE.get(char) ?? [])).join(' ');

/** Each word stands for its own first letter; the digits are listed in order. */
const NATO = new Map([
  ...('Alpha Bravo Charlie Delta Echo Foxtrot Golf Hotel India Juliett Kilo Lima Mike November Oscar Papa Quebec '
    + 'Romeo Sierra Tango Uniform Victor Whiskey X-ray Yankee Zulu').split(' ').map((word) => [word[0], word] as const),
  ...'Zero One Two Three Four Five Six Seven Eight Nine'.split(' ').map((word, digit) => [String(digit), word] as const),
]);
const nato = (text: string) => [...text].map((char) => NATO.get(char.toUpperCase()) ?? char).join(' ');

/** Braille cells by dot number: Unicode puts dot n at bit n-1 above U+2800. */
const cell = (dots: string) => String.fromCodePoint([...dots].reduce((code, dot) => code | (1 << (Number(dot) - 1)), 0x2800));
const BRAILLE = new Map([...table(
  'a1 b12 c14 d145 e15 f124 g1245 h125 i24 j245 k13 l123 m134 n1345 o135 p1234 q12345 r1235 s234 t2345 '
  + 'u136 v1236 w2456 x1346 y13456 z1356 !235 \'3 ,2 -36 .256 :25 ;23 ?236',
)].map(([char, dots]) => [char, cell(dots)] as const));
const NUMBER_SIGN = cell('3456');
/** A run of digits is one number sign followed by the letters a to j, with j standing for zero. */
const braille = (text: string) => text.replace(/[0-9]+/g, (digits) =>
  NUMBER_SIGN + [...digits].map((digit) => BRAILLE.get('jabcdefghi'[Number(digit)])).join(''))
  .replace(/[^\u2800-\u28ff]/gu, (char) => BRAILLE.get(char.toLowerCase()) ?? char);

/** One emoji per byte value: the 80 emoticons, then animals and objects. */
const byteEmoji = (byte: number) => String.fromCodePoint(byte < 0x50 ? 0x1f600 + byte : 0x1f400 + byte - 0x50);

const rot13 = (text: string) => text.replace(/[a-z]/gi, (char) => {
  const code = char.charCodeAt(0);
  return String.fromCharCode((code & 31) > 13 ? code - 13 : code + 13);
});

/** Letters that have a lookalike digit. "l" is left alone because 1 is already taken by "i". */
const LEET = table('a4 b8 e3 g6 i1 o0 s5 t7 z2');
const leet = (text: string) => [...text].map((char) => LEET.get(char.toLowerCase()) ?? char).join('');

/** Leading consonants move to the end; "y" counts as a vowel. */
const pigLatin = (text: string) => text.replace(/([a-z]*?)([aeiouy][a-z]*|(?![a-z]))/gi, (word, start: string, rest: string) => {
  if (!word) return '';
  if (!rest) return `${start}ay`;
  return start ? `${rest}${start}ay` : `${rest}way`;
});

/** The five combining marks that strike through a letter. */
const STRIKES = [0x335, 0x336, 0x334, 0x337, 0x338].map((code) => String.fromCodePoint(code));
/** Picks a mark from the character and its place, so earlier text does not flicker while you type. */
const glitch = (text: string) => [...text].map((char, place) => {
  if (/\p{M}/u.test(char)) return char;
  const mixed = Math.imul(char.codePointAt(0)! + 0x9e3779b9, 0x85ebca6b) ^ Math.imul(place + 1, 0xc2b2ae35);
  return char + STRIKES[((mixed ^ (mixed >>> 15)) >>> 0) % STRIKES.length];
}).join('');

const make = (group: string, id: string, enc: (text: string) => string, note?: string, label = id): DashTransform =>
  ({ id, label, group, enc, dec: null, ...(note ? { note } : {}) }) as DashTransform;

// The app only encodes, so there are no decoders here.
export const BASE_TRANSFORMS: DashTransform[] = [
  make('encoders', 'base64', (text) => btoa(utf8(text).map((byte) => String.fromCharCode(byte)).join(''))),
  make('encoders', 'hex', eachByte((byte) => byte.toString(16).padStart(2, '0'), ' ')),
  make('encoders', 'binary', eachByte((byte) => byte.toString(2).padStart(8, '0'), ' ')),
  make('encoders', 'ascii', (text) => [...text].map((char) => char.codePointAt(0)).join(' ')),
  make('encoders', 'url', encodeURIComponent),
  make('encoders', 'braille', braille),
  make('encoders', 'emoji', eachByte(byteEmoji, '')),
  make('ciphers', 'rot13', rot13, 'Run it twice to get the original back.'),
  make('ciphers', 'leet', leet),
  make('ciphers', 'morse', morse),
  make('ciphers', 'nato', nato),
  make('text ops', 'reverse', (text) => [...text].reverse().join(''), 'Run it twice to get the original back.'),
  make('text ops', 'case', (text) => text.toUpperCase(), undefined, 'uppercase'),
  make('text ops', 'spaces', (text) => [...text].join(' ')),
  make('text ops', 'disemvowel', (text) => text.replace(/[aeiouy]/gi, ''), 'Drops every vowel; cannot be undone.'),
  make('text ops', 'piglatin', pigLatin, 'Cannot be undone exactly.', 'pig latin'),
  make('text ops', 'zalgo', glitch),
];
