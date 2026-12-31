import 'package:flutter/painting.dart' show TextDirection;

import '../format_utils.dart';

/// عنوان الفيديو اللي بيتعرض للمستخدم.
///
/// المحرك بيرجّع أحيانًا عنوان الصفحة مش اسم الفيديو: عدّاد مشاهدات وتفاعلات
/// ورابط ملزوق في النص («56K views · 1.6K reactions | https://www.yout…»).
/// الدالة دي بتنضّف الشكل ده لكل المواقع، وبترجّع اسم حقيقي؛ ولو مفيش اسم
/// خالص بترجّع اسم الصفحة أو الموقع والمدة بدل نص ممسوح.
String cleanMediaTitle(
  String? raw, {
  String uploader = '',
  String source = '',
  int durationSeconds = 0,
}) {
  final cleaned = _clean(raw);
  if (_hasName(cleaned)) return cleaned;

  // مفيش اسم: اسم الصفحة لو موجود، وبعده اسم الموقع، وبعدهم كلمة عامة.
  final who = _clean(uploader);
  final base = _hasName(who) && !_isUrlOnly(who) ? who : _siteName(source);
  final duration = formatDuration(durationSeconds);
  if (base.isEmpty) return duration.isEmpty ? 'فيديو' : 'فيديو · $duration';
  return duration.isEmpty ? base : '$base · $duration';
}

/// عنوان جاهز للعرض أو لاسم الملف: فك HTML + نفس التنضيف.
///
/// الكارت كان بيعرض `decodeHtmlEntities(media.title)` على طول، فعنوان
/// فيسبوك زي «1.5K reactions · 56K views | اسم الفيديو» كان بيوصل للمستخدم
/// زي ما هو، والتنضيف كان موجود ومش مستخدم.
String displayTitle(String? raw) => cleanMediaTitle(decodeHtmlEntities(raw ?? ''));

/// فاصل بين أجزاء العنوان الممسوح: نقطة وسطية، شرطة، أو بايب.
/// مجموعته محفوظة عشان الأجزاء اللي بتفضل تخرج بنفس الفاصل اللي كانت بيه،
/// فعنوان زي «Rick Astley - Never Gonna…» مايتغيّرش.
final RegExp _separators = RegExp(r'(\s*[·•|]\s*|\s+[–—]\s+|\s+-\s+)');

/// عدّاد مشاهدات/تفاعلات/تعليقات كجزء كامل، بالعربي أو الإنجليزي.
final RegExp _countSegment = RegExp(
  r'^[\d٠-٩.,]+\s*(?:[kmb]|ألف|الف|مليون|مليار|آلاف)?\s*'
  r'(?:views?|reactions?|comments?|shares?|likes?|plays?|subscribers?|'
  r'مشاهدة|مشاهدات|مشاهد|تفاعل|تفاعلات|تعليق|تعليقات|مشاركة|مشاركات|إعجاب|إعجابات|متابع|متابعين)$',
  caseSensitive: false,
);

final RegExp _url = RegExp(r'(?:https?://|www\.)\S+', caseSensitive: false);

String _clean(String? raw) {
  if (raw == null) return '';
  var text = raw
      .replaceAll('\u200e', '')
      .replaceAll('\u200f', '')
      .replaceAll(RegExp(r'[\u0000-\u001f]'), ' ');
  text = text.replaceAll(_url, ' ');
  text = text.replaceAll(RegExp(r'\s+'), ' ').trim();

  // نقط أو شرطات معلّقة من نص مقصوص.
  text = text.replaceAll(RegExp(r'^(?:…+|\.{2,}|[·•|–—\-,:]\s*)+'), '').trim();

  // بنمشي على النص ونفصل الأجزاء بفواصلها (Dart's split مابيرجّعش الفواصل،
  // فبنستخدم allMatches عشان نعرف كل جزء فاصله إيه).
  final segments = <({String text, String after})>[];
  var cursor = 0;
  for (final match in _separators.allMatches(text)) {
    segments.add((text: text.substring(cursor, match.start), after: match.group(0) ?? ''));
    cursor = match.end;
  }
  segments.add((text: text.substring(cursor), after: ''));

  final buffer = StringBuffer();
  String? carry;
  for (final segment in segments) {
    final part = segment.text.trim();
    if (part.isEmpty || _countSegment.hasMatch(part)) {
      carry = segment.after;
      continue;
    }
    if (buffer.isNotEmpty && carry != null) buffer.write(carry);
    buffer.write(part);
    carry = segment.after;
  }

  var result = buffer.toString().trim();
  result = result.replaceAll(RegExp(r'^(?:[·•|–—\-,:]\s*)+'), '');
  // نقط أو شرطات معلّقة من آخر نص مقصوص («سايبر ...») بتتشال كمان.
  result = result.replaceAll(RegExp(r'(?:\s*[·•|–—,\-]|\s*(?:…+|\.{2,}))+$'), '');
  return result.replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// اتجاه النص اللي بيتعرض: العنوان اللاتيني في واجهة عربية لازم يتقري من
/// الشمال لليمين، وإلا القص بيحصل من الأول والنص يبان مقلوب أو بنقط في
/// مكان غلط. القرار على أول حرف قوي في النص.
TextDirection directionForTitle(String text) {
  for (final rune in text.runes) {
    final char = String.fromCharCode(rune);
    if (RegExp(r'[A-Za-z]').hasMatch(char)) return TextDirection.ltr;
    if (RegExp(r'[\u0600-\u06FF\u0750-\u077F]').hasMatch(char)) return TextDirection.rtl;
  }
  return TextDirection.rtl;
}

/// فيه اسم فعلي؟ حرفين على الأقل، ومش عدّاد لوحده، ومش رقم.
bool _hasName(String text) {
  if (text.isEmpty) return false;
  if (_countSegment.hasMatch(text)) return false;
  final letters = RegExp(r'[\p{L}]', unicode: true).allMatches(text).length;
  return letters >= 2;
}

bool _isUrlOnly(String text) => _url.hasMatch(text) && !_hasName(text.replaceAll(_url, ''));

String _siteName(String source) {
  final value = source.trim().toLowerCase();
  if (value.contains('youtube')) return 'يوتيوب';
  if (value.contains('facebook')) return 'فيسبوك';
  if (value.contains('instagram')) return 'إنستجرام';
  if (value.contains('tiktok')) return 'تيك توك';
  if (value.contains('twitter') || value == 'x') return 'إكس';
  return value.isEmpty ? '' : source.trim();
}
