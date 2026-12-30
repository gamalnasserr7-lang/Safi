import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/subtitles.dart';
import '../services/ytdlp_service.dart';
import '../theme/app_theme.dart';
import '../widgets/format_sheet.dart';
import '../widgets/media_card.dart';
import '../widgets/search_field.dart';
import '../widgets/search_results.dart';
import '../widgets/update_prompt.dart';
import '../widgets/contact_sheet.dart';
import '../widgets/site_row.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.clipboardOffer,
    required this.onUseClipboard,
    required this.onDismissClipboard,
    required this.media,
    required this.probing,
    required this.error,
    required this.onUrlChanged,
    required this.onFetch,
    required this.onStartDownload,
    required this.folder,
    required this.folders,
    required this.onFolderTap,
    required this.onOpenDownloads,
    required this.isDemo,
    required this.onOpenSite,
    required this.onAudioMode,
    this.onChooseQuality,
    required this.onOpenBrowser,
    this.updateAvailable = false,
    this.updateVersion,
    this.onUpdate,
    this.onOpenSettings,
    required this.onSearch,
    required this.onYoutubeTab,
    this.searchFocus,
    required this.searching,
    required this.searchResults,
    this.searchQuery = '',
    this.mediaUrl,
    required this.onPickResult,
    required this.onDownloadResult,
    required this.onLoadMore,
    this.loadingMore = false,
    this.resultsDone = false,
    this.busyResultId,
    required this.onOpenYoutube,
    this.onPlayMedia,
    this.onPrepareWatch,
    this.onRetryError,
    this.searchText,
  });

  /// رابط لاقاه التطبيق في الحافظة، ومعروض في بانر فوق عشان يبان من غير سكرول.
  final String? clipboardOffer;
  final VoidCallback onUseClipboard;
  final VoidCallback onDismissClipboard;
  final MediaInfo? media;
  final bool probing;
  final String? error;

  /// إعادة الفحص لنفس الرابط من جوّه صندوق الخطأ. null معناها مفيش رابط
  /// يتعاد فحصه، فالزرار مايظهرش.
  final VoidCallback? onRetryError;
  final ValueChanged<String> onUrlChanged;
  final ValueChanged<String> onFetch;
  final void Function(
    FormatOption option,
    List<DownloadOption> extras,
    SubtitleTrack? subtitle, {
    bool embedSubtitle,
    bool hardSubtitle,
  })
  onStartDownload;
  final String folder;
  final SaveFolders folders;
  final VoidCallback onFolderTap;
  final VoidCallback onOpenDownloads;
  final bool isDemo;
  final ValueChanged<String> onOpenSite;
  final VoidCallback onAudioMode;

  /// زرار «اختر الجودة» في الكارت. التطبيق بيوصّله بمسار الفحص، عشان الشيت
  /// مايتفتحش فاضي وهو لسه مافيش جودات. لو مش موصّل (اختبارات الواجهة)
  /// بيفتح الشيت زي الأول.
  final VoidCallback? onChooseQuality;

  /// «المزيد»: بيفتح يوتيوب جوّه التطبيق (متصفح داخلي بالشريط السفلي).
  final VoidCallback onOpenBrowser;
  final VoidCallback onSearch;

  /// تبويب «يوتيوب»: بيودّي على بحث صافي، مش على صفحة يوتيوب.
  final VoidCallback onYoutubeTab;

  /// مؤشر خانة البحث.
  final FocusNode? searchFocus;

  /// نص جاي من برّه (مشاركة/حافظة) بيتعرض في شريط البحث.
  final ValueNotifier<String>? searchText;
  final bool searching;
  final List<SearchResult> searchResults;

  /// رابط الفيديو المعروض في الكارت: خدمة الترجمة محتاجاه.
  final String? mediaUrl;

  /// آخر كلمة بحث. بتفرّق بين «لسه مابحثناش» و«بحثنا ومفيش نتايج».
  final String searchQuery;
  final ValueChanged<SearchResult> onPickResult;
  final ValueChanged<SearchResult> onDownloadResult;
  final VoidCallback onLoadMore;
  final bool loadingMore;
  final bool resultsDone;
  final String? busyResultId;

  /// بيفتح تاب يوتيوب: سرد قناة أو قائمة تشغيل، اختيار فيديوهات، وتنزيلهم.
  final VoidCallback onOpenYoutube;

  /// تشغيل الفيديو على طول من كارت الفيديو (من غير شيت جودة).
  final VoidCallback? onPlayMedia;

  /// تجهيز نسخة للمشاهدة جوّه التطبيق من كارت الفيديو.
  final Future<String> Function(
    FormatOption option,
    void Function(double percent) onProgress,
  )?
  onPrepareWatch;

  /// فيه تحديث فعلي للتطبيق؟ الكارت بيظهر بس لما تكون القيمة دي true.
  final bool updateAvailable;

  /// رقم النسخة الأحدث لو معروف، بيظهر في شريط التحديث.
  final String? updateVersion;

  /// زرار «حدّث» في الشريط: بيفتح تنزيل النسخة الجديدة.
  final VoidCallback? onUpdate;
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    return SafiBackground(
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      'Safi',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: SafiText.title,
                    ),
                  ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(18, 0, 18, 0),
              child: Text('حمّل اللي تحبه، بجودتك.', style: SafiText.meta),
            ),
            const SizedBox(height: 14),
            _Tabs(
              onSearch: onSearch,
              onYouTube: onYoutubeTab,
              onMusic: onAudioMode,
              onMore: onOpenBrowser,
            ),
            const SizedBox(height: 16),
            // شريط التحديث الدائم: بيقعد طول ما فيه نسخة أحدث.
            if (updateAvailable)
              UpdateBar(onUpdate: onUpdate ?? () {}, version: updateVersion),
            // شريط الرابط المنسوخ: سطر رفيع ملزوق في خانة البحث، مكانه
            // بالظبط اللي المستخدم بيروح له عشان يلزق.
            if (clipboardOffer != null)
              _ClipboardBanner(
                url: clipboardOffer!,
                onUse: onUseClipboard,
                onDismiss: onDismissClipboard,
              ),
            SearchField(
              onSubmitted: onFetch,
              onChanged: onUrlChanged,
              busy: probing,
              focusNode: searchFocus,
              textNotifier: searchText,
            ),
            _YoutubeCard(onOpen: onOpenYoutube),
            if (isDemo || kIsWeb) const _DemoBanner(),
            if (error != null)
              _ErrorBox(message: error!, onRetry: onRetryError),
            if (searching)
              const Padding(
                padding: EdgeInsets.fromLTRB(18, 16, 18, 0),
                child: Row(
                  children: [
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: SafiColors.gold,
                      ),
                    ),
                    SizedBox(width: 8),
                    Text(
                      'بيدوّر…',
                      style: TextStyle(fontSize: 11.5, color: SafiColors.muted),
                    ),
                  ],
                ),
              ),
            // بحث خلص ومفيش نتايج: السطر بيفضل على الشاشة، مش سناك بيختفي.
            if (!searching &&
                searchResults.isEmpty &&
                searchQuery.isNotEmpty &&
                error == null)
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.04),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: SafiColors.line),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.search_off_rounded,
                        size: 17,
                        color: SafiColors.muted,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'مفيش نتايج لـ«$searchQuery». جرّب كلمة تانية أو الصق رابط الفيديو.',
                          style: SafiText.meta.copyWith(fontSize: 11.5),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (!searching && searchResults.isNotEmpty)
              SearchResultsList(
                results: searchResults,
                onPick: onPickResult,
                onDownload: onDownloadResult,
                busyId: busyResultId,
                onLoadMore: onLoadMore,
                loadingMore: loadingMore,
                resultsDone: resultsDone,
              ),
            const SizedBox(height: 18),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 18),
              child: Align(
                alignment: Alignment.centerRight,
                child: Text('عرض المواقع', style: SafiText.label),
              ),
            ),
            const SizedBox(height: 10),
            SiteRow(onOpen: onOpenSite, onMore: onOpenBrowser),
            if (media != null)
              MediaCard(
                media: media!,
                // علامة التشغيل في الكارت لازم تروح لمسار التشغيل فعلًا.
                onPlay: onPlayMedia,
                onChooseQuality:
                    onChooseQuality ??
                    () => showFormatSheet(
                      context: context,
                      media: media!,
                      videoUrl: mediaUrl,
                      folder: folder,
                      folders: folders,
                      onStart: onStartDownload,
                      onPrepareWatch: onPrepareWatch,
                    ),
                onOpenDownloads: onOpenDownloads,
              )
            else if (clipboardOffer == null)
              // وفيه رابط في الحافظة معروض فوق؟ الكارت ده بيقول نفس الكلام
              // مرتين، فبيغيب لحد ما الشريط يتقفل.
              const _EmptyCard(),
            const SizedBox(height: 18),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Text(
                'الفيديو في ${folders.video} (الجاليري) والصوت في ${folders.audio} (الموسيقى والملفات) · بدون إعلانات ولا تتبع',
                textAlign: TextAlign.center,
                style: SafiText.meta.copyWith(fontSize: 10.5),
              ),
            ),
            // سطر هادي: مش إعلان، ومش زرار كبير — بيفتح نفس شيت التواصل.
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Center(
                child: InkWell(
                  onTap: () => showContactSheet(context),
                  borderRadius: BorderRadius.circular(8),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    child: Text(
                      'فيه حاجة مش شغالة؟ كلّمني',
                      style: TextStyle(fontSize: 10.5, color: SafiColors.muted),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// كارت «اختار فيديوهات من قائمة تشغيل»: الطريق لشاشة القناة/القائمة من
/// غير ما نزوّد خانة رابعة في الشريط.
///
/// الشكل: شريط دهبي رفيع على حرف البداية، أيقونة دهبية مدوّرة، والعنوان
/// أبيض عشان الدهبي يبقى الإطار مش النص. مع سهم في الآخر: الشريط بيقول
/// «ده بانر»، والسهم بيقول «بيفتح حاجة».
class _YoutubeCard extends StatelessWidget {
  const _YoutubeCard({required this.onOpen});

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: SafiColors.gold.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: SafiColors.gold.withValues(alpha: 0.22)),
          ),
          child: Row(
            children: [
              // الشريط الدهبي: أول حاجة في اتجاه القراءة.
              Container(width: 3, height: 62, color: SafiColors.gold),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: SafiColors.gold.withValues(alpha: 0.16),
                        ),
                        child: const Icon(
                          Icons.playlist_add_rounded,
                          size: 19,
                          color: SafiColors.gold,
                        ),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'اختار فيديوهات من قائمة تشغيل',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: SafiColors.text,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'قناة أو قائمة تشغيل — اختار اللي انت عايزه',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: SafiText.meta.copyWith(fontSize: 9.5),
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.chevron_left_rounded,
                        size: 18,
                        color: SafiColors.gold,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// كارت التحديث: بيظهر في الرئيسية بس لما يكون فيه تحديث فعلي، وبيفتح
/// الإعدادات على طول. مفيش جوّه لينك ولا زرار تحميل.
/// شرائح الإجراءات السريعة: بحث، يوتيوب، الموسيقى، المزيد.
/// «المزيد» بيفتح يوتيوب جوّه التطبيق في متصفح داخلي.
class _Tabs extends StatelessWidget {
  const _Tabs({
    required this.onSearch,
    required this.onYouTube,
    required this.onMusic,
    required this.onMore,
  });

  final VoidCallback onSearch;
  final VoidCallback onYouTube;
  final VoidCallback onMusic;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final tabs =
        <({String label, IconData icon, VoidCallback tap, bool primary})>[
          (
            label: 'بحث',
            icon: Icons.search_rounded,
            tap: onSearch,
            primary: true,
          ),
          (
            label: 'YouTube',
            icon: Icons.play_circle_outline_rounded,
            tap: onYouTube,
            primary: false,
          ),
          (
            label: 'الموسيقى',
            icon: Icons.music_note_rounded,
            tap: onMusic,
            primary: false,
          ),
          (
            label: 'المزيد',
            icon: Icons.more_horiz_rounded,
            tap: onMore,
            primary: false,
          ),
        ];
    return SizedBox(
      height: 34,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        itemCount: tabs.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final tab = tabs[index];
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: tab.tap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 13),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: tab.primary
                    ? SafiColors.gold.withValues(alpha: 0.16)
                    : Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(SafiRadius.chip),
                border: Border.all(
                  color: tab.primary
                      ? SafiColors.gold.withValues(alpha: 0.5)
                      : SafiColors.edge,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    tab.icon,
                    size: 15,
                    color: tab.primary ? SafiColors.gold : SafiColors.muted,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    tab.label,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: tab.primary ? SafiColors.gold : SafiColors.muted,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard();

  @override
  Widget build(BuildContext context) {
    return SafiCard(
      margin: const EdgeInsets.fromLTRB(18, 16, 18, 0),
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
      child: Column(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: SafiColors.gold.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: SafiColors.gold.withValues(alpha: 0.22),
              ),
            ),
            child: const Icon(
              Icons.link_rounded,
              color: SafiColors.gold,
              size: 22,
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'الصق رابط للبدء',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            'الصق الرابط في الشريط فوق، اضغط البحث، وبعدها اختار الجودة.\nفيديو MP4 أو صوت MP3/M4A، وفي مجلدك.',
            textAlign: TextAlign.center,
            style: SafiText.meta.copyWith(height: 1.7),
          ),
        ],
      ),
    );
  }
}

class _DemoBanner extends StatelessWidget {
  const _DemoBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(18, 12, 18, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: SafiColors.goldDim,
        borderRadius: BorderRadius.circular(SafiRadius.small),
        border: Border.all(color: SafiColors.gold.withValues(alpha: 0.22)),
      ),
      child: Text(
        kIsWeb
            ? 'دي نسخة تجريبية في المتصفح: الواجهة والخطوات شغالة للعرض، والتنزيل نفسه بيشتغل في تطبيق ويندوز أو أندرويد.'
            : 'محرك التنزيل (youtubedl-android) لسه مش موصول في هذا البناء، فالصور والجودات هنا للعرض بس.',
        style: const TextStyle(
          fontSize: 10.5,
          height: 1.6,
          color: SafiColors.gold,
        ),
      ),
    );
  }
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.message, this.onRetry});

  final String message;

  /// إعادة المحاولة لنفس الرابط: بتظهر بس لما يكون فيه رابط يتعاد فحصه.
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(18, 12, 18, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: SafiColors.red.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(SafiRadius.small),
        border: Border.all(color: SafiColors.red.withValues(alpha: 0.24)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline, size: 16, color: SafiColors.red),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                fontSize: 11.5,
                height: 1.6,
                color: Color(0xFFFCA5A5),
              ),
            ),
          ),
          if (onRetry != null)
            TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(
                foregroundColor: SafiColors.gold,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text(
                'جرّب تاني',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
              ),
            ),
        ],
      ),
    );
  }
}

/// شريط «فيه رابط في الحافظة»: سطر واحد رفيع فوق خانة البحث بالظبط.
///
/// قبل كده كان بانر في وسط الصفحة، فالمستخدم كان بينزل يلزق ومايلاقيهوش.
/// دلوقتي هو ملزوق في المكان اللي بيروح له، وبـ✕ يقفله، وبيفضل مقفول لحد
/// ما ينسخ رابط جديد.
class _ClipboardBanner extends StatelessWidget {
  const _ClipboardBanner({
    required this.url,
    required this.onUse,
    required this.onDismiss,
  });

  final String url;
  final VoidCallback onUse;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 36,
      margin: const EdgeInsets.fromLTRB(18, 0, 18, 8),
      padding: const EdgeInsets.fromLTRB(10, 0, 2, 0),
      decoration: BoxDecoration(
        color: SafiColors.gold.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: SafiColors.gold.withValues(alpha: 0.30)),
      ),
      child: Row(
        children: [
          const Icon(Icons.link_rounded, size: 14, color: SafiColors.gold),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              url,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.right,
              style: SafiText.meta.copyWith(fontSize: 11),
            ),
          ),
          const SizedBox(width: 6),
          InkWell(
            onTap: onUse,
            borderRadius: BorderRadius.circular(999),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: SafiColors.gold,
                borderRadius: BorderRadius.circular(999),
              ),
              child: const Text(
                'استخدمه',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF14100A),
                ),
              ),
            ),
          ),
          SizedBox(
            width: 28,
            height: 28,
            child: InkWell(
              onTap: onDismiss,
              borderRadius: BorderRadius.circular(999),
              child: const Icon(
                Icons.close_rounded,
                size: 15,
                color: SafiColors.muted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
