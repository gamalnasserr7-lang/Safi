'use strict';

// The link checker, in one place on the desktop side.
//
// Same rules as android/lib/services/url_validator.dart and
// android/.../UrlValidator.kt, and the tests in all three use the same case
// list. A change here belongs in the other two at the same time.
//
// Why it matters: yt-dlp accepts local paths and private-network addresses, and
// this app takes the link straight from the user.

const ALLOWED_SCHEMES = new Set(['http:', 'https:']);

// Control characters and newlines never belong in a URL and can be used to
// smuggle a second argument past a parser.
// eslint-disable-next-line no-control-regex
const CONTROL = /[\u0000-\u001F\u007F]/;

// localhost, 127/8, 10/8, 172.16/12, 192.168/16, 169.254/16 and ::1.
function isLocalOrPrivateHost(host) {
  let value = String(host || '').toLowerCase().trim();
  if (value.startsWith('[') && value.endsWith(']')) value = value.slice(1, -1);
  if (!value) return true;
  if (value === 'localhost' || value.endsWith('.localhost')) return true;
  if (value === '::1' || value === '0:0:0:0:0:0:0:1') return true;
  if (value.startsWith('::ffff:')) {
    // Node's URL parser normalises an IPv4-mapped address to hex groups
    // (::ffff:127.0.0.1 becomes ::ffff:7f00:1), so both shapes are handled.
    const rest = value.slice(7);
    if (rest.includes('.')) {
      value = rest;
    } else {
      const groups = rest.split(':');
      if (groups.length === 2 && /^[0-9a-f]{1,4}$/.test(groups[0]) && /^[0-9a-f]{1,4}$/.test(groups[1])) {
        const high = parseInt(groups[0], 16);
        const low = parseInt(groups[1], 16);
        value = `${(high >> 8) & 255}.${high & 255}.${(low >> 8) & 255}.${low & 255}`;
      }
    }
  }

  const parts = value.split('.');
  if (parts.length !== 4) return false;
  const octets = [];
  for (const part of parts) {
    if (!part || part.length > 3) return false;
    if (!/^\d+$/.test(part)) return false;
    const number = Number(part);
    if (number < 0 || number > 255) return false;
    octets.push(number);
  }
  if (octets[0] === 0 || octets[0] === 127) return true;
  if (octets[0] === 10) return true;
  if (octets[0] === 192 && octets[1] === 168) return true;
  if (octets[0] === 172 && octets[1] >= 16 && octets[1] <= 31) return true;
  if (octets[0] === 169 && octets[1] === 254) return true;
  return false;
}

// The reason a link is refused, in Arabic, or null when it is fine.
function problem(raw) {
  const text = String(raw ?? '').trim();
  if (!text) return 'الرابط فاضي.';
  if (CONTROL.test(text)) return 'الرابط فيه حروف غير مسموحة.';
  if (text.startsWith('-')) return 'الرابط مش صحيح.';

  let parsed;
  try {
    parsed = new URL(text);
  } catch {
    return 'الرابط مش مفهوم. الصق رابط كامل يبدأ بـ https://';
  }
  if (!ALLOWED_SCHEMES.has(parsed.protocol)) {
    return 'الروابط المسموحة بتبدأ بـ http:// أو https:// بس.';
  }
  if (!parsed.hostname) return 'الرابط ناقص، تأكد إن فيه اسم موقع بعد https://';
  if (isLocalOrPrivateHost(parsed.hostname)) {
    return 'الرابط بيشاور على شبكة محلية أو على الجهاز نفسه، وده مش مسموح.';
  }
  return null;
}

// The cleaned link, or a thrown Error carrying the Arabic reason.
function assertHttpUrl(raw) {
  const reason = problem(raw);
  if (reason) throw new Error(reason);
  return new URL(String(raw).trim()).toString();
}

module.exports = { problem, assertHttpUrl, isLocalOrPrivateHost };
