import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import 'browser_policy.dart';

/// موقع في صف «عرض المواقع»، ومكانه اللي بيفتح فيه المتصفح الداخلي.
///
/// الجدول ده هو المصدر الوحيد: الشريحة واسمها واللون والعنوان اللي بتفتحه
/// كلهم من هنا، فمستحيل الاتنين يتفرّقوا. العنوان هنا هو عنوان الموبايل
/// لما الموقع يكون له عنوان مخصوص، مش جوّه الشريحة.
class BrowserSite {
  const BrowserSite({
    required this.name,
    required this.url,
    required this.color,
    required this.glyph,
  });

  final String name;

  /// عنوان الموبايل اللي المتصفح الداخلي بيفتحه.
  final String url;

  final Color color;

  /// الحرف أو الرمز اللي بيظهر في الشريحة بدل أيقونة.
  final String glyph;
}

const List<BrowserSite> browserSites = <BrowserSite>[
  BrowserSite(
    name: 'YouTube',
    url: youtubeBrowserHome,
    color: Color(0xFFFF2D2D),
    glyph: '\u25B6',
  ),
  BrowserSite(
    name: 'Facebook',
    url: 'https://m.facebook.com/',
    color: Color(0xFF1877F2),
    glyph: 'f',
  ),
  BrowserSite(
    name: 'TikTok',
    url: 'https://www.tiktok.com/',
    color: Color(0xFF16181A),
    glyph: '\u266A',
  ),
  BrowserSite(
    name: 'Instagram',
    url: 'https://www.instagram.com/',
    color: Color(0xFFE1306C),
    glyph: '\u25CE',
  ),
  BrowserSite(
    name: 'X',
    url: 'https://x.com/',
    color: Color(0xFF16181A),
    glyph: 'X',
  ),
  BrowserSite(
    name: 'Vimeo',
    url: 'https://vimeo.com/',
    color: Color(0xFF1AB7EA),
    glyph: 'V',
  ),
  BrowserSite(
    name: 'SoundCloud',
    url: 'https://soundcloud.com/',
    color: Color(0xFFFF5500),
    glyph: '\u2601',
  ),
  BrowserSite(
    name: 'Twitch',
    url: 'https://www.twitch.tv/',
    color: Color(0xFF9146FF),
    glyph: '\u25B7',
  ),
];

/// اسم الشريحة اللي مالهاش موقع: بيفتح المتصفح على يوتيوب كمدخل عام.
const String moreChipLabel = 'المزيد';

/// لون شريحة «المزيد» في صف المواقع.
const Color moreChipColor = SafiColors.gold;

/// اسم الشريحة اللي العنوان ده بتاعها، أو «المزيد» لما يكون المتصفح اتفتح
/// من غير عنوان أصلًا.
String siteTitleFor(String? url) {
  if (url == null) return moreChipLabel;
  for (final site in browserSites) {
    if (site.url == url) return site.name;
  }
  return moreChipLabel;
}
