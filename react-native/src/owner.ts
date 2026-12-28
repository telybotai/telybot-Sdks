/**
 * Whose the waiting replies are (CONTRACT.md rule 11): the same rule as the
 * Android SDK's `TelyBotRules` and `TelyBotOwner`. No imports, and nothing
 * Hermes may lack (`atob`, `TextEncoder`, `crypto.subtle`, `Buffer`), so it is
 * written out here.
 */

const BASE64URL = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_';

/** The text of an unpadded base64url part holding UTF-8, or null. */
function decodePart(part: string): string | null {
  const text = part.replace(/=+$/, '');
  if (text.length % 4 === 1) return null;
  let percent = '';
  let bits = 0;
  let held = 0;
  for (const c of text) {
    const v = BASE64URL.indexOf(c);
    if (v < 0) return null;
    bits = ((bits << 6) | v) & 0xffffff;
    held += 6;
    if (held >= 8) {
      held -= 8;
      const byte = (bits >> held) & 0xff;
      percent += (byte < 16 ? '%0' : '%') + byte.toString(16);
    }
  }
  try {
    return decodeURIComponent(percent);
  } catch {
    return null;
  }
}

function utf8(text: string): number[] {
  const bytes: number[] = [];
  for (const c of text) {
    let n = c.codePointAt(0)!;
    if (n >= 0xd800 && n <= 0xdfff) n = 0xfffd;
    if (n < 0x80) bytes.push(n);
    else if (n < 0x800) bytes.push(0xc0 | (n >> 6), 0x80 | (n & 63));
    else if (n < 0x10000) bytes.push(0xe0 | (n >> 12), 0x80 | ((n >> 6) & 63), 0x80 | (n & 63));
    else bytes.push(0xf0 | (n >> 18), 0x80 | ((n >> 12) & 63), 0x80 | ((n >> 6) & 63), 0x80 | (n & 63));
  }
  return bytes;
}

// SHA-256, FIPS 180-4.
const K = [
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
  0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
  0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
  0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
  0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
  0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
  0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
  0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
];

const rotr = (x: number, n: number): number => (x >>> n) | (x << (32 - n));

/** The SHA-256 of the UTF-8 of `text`, as 64 hex characters. */
export function sha256Hex(text: string): string {
  const data = utf8(text);
  const bits = data.length * 8;
  // A 1 bit, zeros, and the length in bits: whole 64-byte blocks.
  data.push(0x80);
  while (data.length % 64 !== 56) data.push(0);
  for (const word of [Math.floor(bits / 0x100000000), bits >>> 0]) {
    data.push((word >>> 24) & 0xff, (word >>> 16) & 0xff, (word >>> 8) & 0xff, word & 0xff);
  }

  const h = [0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19];
  const w: number[] = new Array(64);
  for (let block = 0; block < data.length; block += 64) {
    for (let i = 0; i < 16; i++) {
      const at = block + i * 4;
      w[i] = (data[at]! << 24) | (data[at + 1]! << 16) | (data[at + 2]! << 8) | data[at + 3]!;
    }
    for (let i = 16; i < 64; i++) {
      const x = w[i - 15]!;
      const y = w[i - 2]!;
      const s0 = rotr(x, 7) ^ rotr(x, 18) ^ (x >>> 3);
      const s1 = rotr(y, 17) ^ rotr(y, 19) ^ (y >>> 10);
      w[i] = (w[i - 16]! + s0 + w[i - 7]! + s1) | 0;
    }
    let [a, b, c, d, e, f, g, j] = h as [number, number, number, number, number, number, number, number];
    for (let i = 0; i < 64; i++) {
      const s1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
      const t1 = (j + s1 + ((e & f) ^ (~e & g)) + K[i]! + w[i]!) | 0;
      const s0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
      const t2 = (s0 + ((a & b) ^ (a & c) ^ (b & c))) | 0;
      j = g;
      g = f;
      f = e;
      e = (d + t1) | 0;
      d = c;
      c = b;
      b = a;
      a = (t1 + t2) | 0;
    }
    [a, b, c, d, e, f, g, j].forEach((v, i) => {
      h[i] = (h[i]! + v) | 0;
    });
  }
  return h.map((v) => ('0000000' + (v >>> 0).toString(16)).slice(-8)).join('');
}

/**
 * Who a `userToken` says the customer is: its payload's `sub`, a string or a
 * number, read WITHOUT verifying it (the server does that). Null for anything
 * else: the customer is unknown.
 */
export function tokenSubject(token: string): string | null {
  const parts = token.split('.');
  if (parts.length !== 3) return null;
  const payload = decodePart(parts[1]!);
  if (payload === null) return null;
  let claims: unknown;
  try {
    claims = JSON.parse(payload);
  } catch {
    return null;
  }
  if (!claims || typeof claims !== 'object' || Array.isArray(claims)) return null;
  const sub = (claims as {sub?: unknown}).sub;
  if (typeof sub === 'string') return sub || null;
  // A number too big to be held exactly would be another customer's as well.
  return typeof sub === 'number' && Math.abs(sub) <= Number.MAX_SAFE_INTEGER ? String(sub) : null;
}

/**
 * The short, one-way mark of whose the waiting replies are: it is what is kept
 * in memory and in `storage`, never the id or the token. An unknown customer is
 * the token itself, so only the very same token is the same customer. Null for
 * no token.
 */
export function ownerMark(token: string | null | undefined): string | null {
  if (!token) return null;
  const sub = tokenSubject(token);
  return sha256Hex(sub !== null ? 'sub:' + sub : 'token:' + token).slice(0, 16);
}

/**
 * Whether the waiting replies and the unread mark go. `stored`: the mark kept
 * beside the waits; `previous` and `next`: the marks of the token replaced and
 * the new one; `signedOut`: the app said the customer signed out, whoever they
 * were (the native `clearUser()`).
 */
export function forgetsWaits(stored: string | null, previous: string | null, next: string | null, signedOut: boolean): boolean {
  return signedOut || (previous !== null && previous !== next) || (stored !== null && stored !== next);
}

/** Whose the waiting replies are, across a `userToken` and the read of `storage`, in either order. */
export class TelyBotOwner {
  /** The mark kept beside the waits; null for a visitor's. */
  mark: string | null = null;

  /** The app has said who is signed in, and who last. */
  private said = false;
  private user: string | null = null;

  /** Told to forget before the stored copy was read: it goes when it is. */
  private dropStored = false;
  private hasRead = false;

  /** A customer, or nobody, from now on. True: forget the waits and the unread mark. */
  userSaid(previous: string | null, next: string | null, signedOut: boolean): boolean {
    const forget = forgetsWaits(this.mark, previous, next, signedOut);
    this.said = true;
    this.user = next;
    this.mark = next;
    if (forget && !this.hasRead) this.dropStored = true;
    return forget;
  }

  /**
   * The stored copy was read, kept under `stored`. True: it is not this
   * customer's. An app that has said nothing keeps it as it is.
   */
  read(stored: string | null): boolean {
    const drop = this.dropStored || (this.said && forgetsWaits(stored, null, this.user, false));
    this.mark = this.said ? this.user : stored;
    this.dropStored = false;
    this.hasRead = true;
    return drop;
  }

  /** The page listed its waits: they are whoever is signed in now. */
  listed(): void {
    this.mark = this.user;
  }
}
