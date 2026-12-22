// Author: Claude Opus 5.6 Low
// Date: 22-December-2026
// PURPOSE: The browser functions DASH expects but Apple's bare JavaScript engine does not provide:
//          TextEncoder, TextDecoder, btoa and atob. Must be evaluated BEFORE dash-engine.js, because
//          DASH creates its encoders while its modules load. Follows the WHATWG Encoding and Base64
//          rules (fatal mode, byte-order-mark handling, maximal-subpart replacement) so output matches
//          the website byte for byte; scripts/make-golden.mjs and swift test check that against Node.
// SRP/DRY check: Pass - platform gap filling only; no DASH logic.
(function (g) {
  'use strict';
  if (!g.TextEncoder) {
    g.TextEncoder = class TextEncoder {
      get encoding() { return 'utf-8'; }
      encode(input) {
        const s = input === undefined ? '' : String(input);
        const out = [];
        // String iteration walks code points; an unpaired surrogate comes through alone and becomes U+FFFD.
        for (const ch of s) {
          let c = ch.codePointAt(0);
          if (c >= 0xd800 && c <= 0xdfff) c = 0xfffd;
          if (c < 0x80) out.push(c);
          else if (c < 0x800) out.push(0xc0 | (c >> 6), 0x80 | (c & 63));
          else if (c < 0x10000) out.push(0xe0 | (c >> 12), 0x80 | ((c >> 6) & 63), 0x80 | (c & 63));
          else out.push(0xf0 | (c >> 18), 0x80 | ((c >> 12) & 63), 0x80 | ((c >> 6) & 63), 0x80 | (c & 63));
        }
        return Uint8Array.from(out);
      }
    };
  }
  if (!g.TextDecoder) {
    g.TextDecoder = class TextDecoder {
      constructor(label, options) {
        const name = String(label === undefined ? 'utf-8' : label).trim().toLowerCase();
        if (name !== 'utf-8' && name !== 'utf8') throw new RangeError('unsupported encoding: ' + name);
        this.fatal = !!(options && options.fatal);
        this.ignoreBOM = !!(options && options.ignoreBOM);
      }
      get encoding() { return 'utf-8'; }
      decode(input) {
        const b = input === undefined ? new Uint8Array(0)
          : ArrayBuffer.isView(input) ? new Uint8Array(input.buffer, input.byteOffset, input.byteLength)
          : new Uint8Array(input);
        const parts = [];
        const bad = () => {
          if (this.fatal) throw new TypeError('The encoded data was not valid for encoding utf-8');
          parts.push('\ufffd');
        };
        let need = 0, seen = 0, cp = 0, lower = 0x80, upper = 0xbf;
        for (let i = 0; i < b.length; i++) {
          const x = b[i];
          if (need === 0) {
            if (x < 0x80) parts.push(String.fromCharCode(x));
            else if (x >= 0xc2 && x <= 0xdf) { need = 1; cp = x & 0x1f; }
            else if (x >= 0xe0 && x <= 0xef) {
              if (x === 0xe0) lower = 0xa0;   // no overlong three-byte forms
              if (x === 0xed) upper = 0x9f;   // no encoded surrogates
              need = 2; cp = x & 0x0f;
            } else if (x >= 0xf0 && x <= 0xf4) {
              if (x === 0xf0) lower = 0x90;   // no overlong four-byte forms
              if (x === 0xf4) upper = 0x8f;   // nothing above U+10FFFF
              need = 3; cp = x & 0x07;
            } else bad();
            continue;
          }
          if (x < lower || x > upper) {
            need = seen = cp = 0; lower = 0x80; upper = 0xbf;
            bad();
            i--;                               // this byte may start a new character, so read it again
            continue;
          }
          lower = 0x80; upper = 0xbf;
          cp = (cp << 6) | (x & 63);
          if (++seen === need) { parts.push(String.fromCodePoint(cp)); need = seen = cp = 0; }
        }
        if (need !== 0) bad();
        const text = parts.join('');
        return !this.ignoreBOM && text.charCodeAt(0) === 0xfeff ? text.slice(1) : text;
      }
    };
  }
  const B64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
  if (!g.btoa) {
    g.btoa = function (input) {
      const s = String(input);
      let out = '';
      for (let i = 0; i < s.length; i += 3) {
        const a = s.charCodeAt(i), b = s.charCodeAt(i + 1), c = s.charCodeAt(i + 2);
        if (a > 255 || b > 255 || c > 255) throw new Error('Invalid character');
        // charCodeAt past the end is NaN; NaN in a bit operation counts as 0, which is the padding we want.
        out += B64[a >> 2] + B64[((a & 3) << 4) | (b >> 4)]
          + (i + 1 < s.length ? B64[((b & 15) << 2) | (c >> 6)] : '=')
          + (i + 2 < s.length ? B64[c & 63] : '=');
      }
      return out;
    };
  }
  if (!g.atob) {
    g.atob = function (input) {
      let s = String(input).replace(/[\t\n\f\r ]+/g, '');
      if (s.length % 4 === 0) s = s.replace(/==?$/, '');
      if (s.length % 4 === 1 || /[^A-Za-z0-9+/]/.test(s)) {
        throw new Error('The string to be decoded is not correctly encoded.');
      }
      let out = '', bits = 0, value = 0;
      for (const ch of s) {
        value = ((value << 6) | B64.indexOf(ch)) & 0xffffff;
        bits += 6;
        if (bits >= 8) { bits -= 8; out += String.fromCharCode((value >> bits) & 255); }
      }
      return out;
    };
  }
})(globalThis);
