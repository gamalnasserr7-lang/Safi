import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/ytdlp_service.dart';
import '../theme/app_theme.dart';
import '../widgets/format_sheet.dart';
import '../widgets/media_card.dart';
import '../widgets/search_field.dart';
import '../widgets/search_results.dart';
import '../widgets/site_row.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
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
    required this.onMore,
    required this.onSearch,
    required this.searching,
    required this.searchResults,
    required this.onPickResult,
  });

  final MediaInfo? media;
  final bool probing;
  final String? error;
  final ValueChanged<String> onUrlChanged;
  final ValueChanged<String> onFetch;
  final void Function(FormatOption option, List<DownloadOption> extras) onStartDownload;
  final String folder;
  final SaveFolders folders;
  final VoidCallback onFolderTap;
  final VoidCallback onOpenDownloads;
  final bool isDemo;
  final ValueChanged<String> onOpenSite;
  final VoidCallback onAudioMode;
  final VoidCallback onMore;
  final VoidCallback onSearch;
  final bool searching;
  final List<SearchResult> searchResults;
  final ValueChanged<SearchResult> onPickResult;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Tabs(
            onSearch: onSearch,
            onYouTube: () => onOpenSite('https://www.youtube.com'),
            onMusic: onAudioMode,
            onMore: onMore,
          ),
          const SizedBox(height: 18),
          const Text(
            'Safi',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 46,
              fontWeight: FontWeight.w900,
              letterSpacing: -1.5,
              color: SafiColors.gold,
              height: 1,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'صافي · تنزيل نضيف من غير إعلانات',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: SafiColors.muted),
          ),
          const SizedBox(height: 18),
          SearchField(
            onSubmitted: onFetch,
            onChanged: onUrlChanged,
            busy: probing,
          ),
          if (isDemo || kIsWeb) const _DemoBanner(),
          if (error != null) _ErrorBox(message: error!),
          if (searching)
            const Padding(
              padding: EdgeInsets.fromLTRB(18, 16, 18, 0),
              child: Row(
                children: [
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2, color: SafiColors.gold),
                  ),
                  SizedBox(width: 8),
                  Text('بيدوّر…', style: TextStyle(fontSize: 11.5, color: SafiColors.muted)),
                ],
              ),
            ),
          if (!searching && searchResults.isNotEmpty)
            SearchResultsList(results: searchResults, onPick: onPickResult),
          const SizedBox(height: 18),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 18),
            child: Align(
              alignment: Alignment.centerRight,
              child: Text('عرض المواقع', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: SafiColors.muted)),
            ),
          ),
          const SizedBox(height: 10),
          SiteRow(onOpen: onOpenSite, onMore: onMore),
          if (media != null)
            MediaCard(
              media: media!,
              onChooseQuality: () => showFormatSheet(
                context: context,
                media: media!,
                folder: folder,
                folders: folders,
                onStart: onStartDownload,
              ),
              onOpenDownloads: onOpenDownloads,
            )
          else
            const _EmptyCard(),
          const SizedBox(height: 18),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Text(
              'الفيديو في ${folders.video} (الجاليري) والصوت في ${folders.audio} (الموسيقى والملفات) · بدون إعلانات ولا تتبع',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 10.5, color: SafiColors.muted),
            ),
          ),
        ],
      ),
    );
  }

}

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
    final tabs = <({String label, VoidCallback tap})>[
      (label: 'بحث', tap: onSearch),
      (label: 'YouTube', tap: onYouTube),
      (label: 'الموسيقى', tap: onMusic),
      (label: 'المزيد', tap: onMore),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < tabs.length; i++)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: tabs[i].tap,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                child: Column(
                  children: [
                    Text(
                      tabs[i].label,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: i == 0 ? FontWeight.w700 : FontWeight.w400,
                        color: i == 0 ? Colors.white : SafiColors.muted,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      height: 3,
                      width: i == 0 ? 26 : 0,
                      decoration: BoxDecoration(
                        color: SafiColors.gold,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(18, 16, 18, 0),
      padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 20),
      decoration: BoxDecoration(
        color: const Color(0x14FFFFFF),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0x1FFFFFFF)),
      ),
      child: Column(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: SafiColors.goldDim,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0x33FFC61A)),
            ),
            child: const Icon(Icons.link, color: SafiColors.gold, size: 22),
          ),
          const SizedBox(height: 12),
          const Text(
            'الصق رابط للبدء',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          const Text(
            'الصق الرابط في الشريط فوق، اضغط البحث، وبعدها اختار الجودة.\nفيديو MP4 أو صوت MP3/M4A، وفي مجلدك.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11.5, height: 1.6, color: SafiColors.muted),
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
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0x33FFC61A)),
      ),
      child: Text(
        kIsWeb
            ? 'دي نسخة تجريبية في المتصفح: الواجهة والخطوات شغالة للعرض، والتنزيل نفسه بيشتغل في تطبيق ويندوز أو أندرويد.'
            : 'محرك التنزيل (youtubedl-android) لسه مش موصول في هذا البناء، فالصور والجودات هنا للعرض بس.',
        style: const TextStyle(fontSize: 10.5, height: 1.6, color: SafiColors.gold),
      ),
    );
  }
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(18, 12, 18, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0x14F87171),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0x33F87171)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline, size: 16, color: SafiColors.red),
          const SizedBox(width: 8),
          Expanded(
            child: Text(message, style: const TextStyle(fontSize: 11.5, height: 1.6, color: Color(0xFFFCA5A5))),
          ),
        ],
      ),
    );
  }
}
