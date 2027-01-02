'use strict';

// Sources the app refuses to download from.
//
// This is deliberately a plain list of domains checked against the pasted link.
// The app does not inspect, sample or classify video content, and it never asks
// a server what a link contains. It only refuses links that point at a site on
// this list, which keeps the behaviour honest and predictable.
//
// To extend it, add a bare domain (no scheme, no "www."). Subdomains of a listed
// domain are refused too, so "example.com" also covers "m.example.com".

const BLOCKED_DOMAINS = [
  'pornhub.com',
  'xvideos.com',
  'xnxx.com',
  'xhamster.com',
  'xhamster2.com',
  'redtube.com',
  'youporn.com',
  'spankbang.com',
  'beeg.com',
  'txxx.com',
  'hclips.com',
  'tube8.com',
  'porntrex.com',
  'motherless.com',
  'eporner.com',
  'sex.com',
  'brazzers.com',
  'realitykings.com',
  'bangbros.com',
  'naughtyamerica.com',
  'chaturbate.com',
  'stripchat.com',
  'livejasmin.com',
  'cam4.com',
  'bongacams.com',
  'onlyfans.com',
  'fansly.com',
  'manyvids.com',
];

function hostOf(rawUrl) {
  try {
    return new URL(String(rawUrl || '').trim()).hostname.toLowerCase().replace(/\.$/, '');
  } catch {
    return '';
  }
}

function isBlockedHost(host) {
  if (!host) return false;
  return BLOCKED_DOMAINS.some((domain) => host === domain || host.endsWith(`.${domain}`));
}

// Returns the matched domain, or null when the link is allowed.
function blockedDomain(rawUrl) {
  const host = hostOf(rawUrl);
  if (!host) return null;
  return BLOCKED_DOMAINS.find((domain) => host === domain || host.endsWith(`.${domain}`)) || null;
}

const REFUSAL_MESSAGE =
  'الرابط ده بيشاور على موقع التطبيق بيرفض التنزيل منه. القائمة فيها مواقع معروفة، ' +
  'والتطبيق مابيفحصش محتوى الفيديو، هو بس بيقارن الرابط بالقائمة دي.';

module.exports = { BLOCKED_DOMAINS, REFUSAL_MESSAGE, blockedDomain, isBlockedHost };
