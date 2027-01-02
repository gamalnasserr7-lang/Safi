import 'package:material_ui/material_ui.dart';

import '../services/subtitles.dart';

/// قايمة لغات الترجمة بشكل واحد في كل الشاشات.
///
/// الترتيب: العربي، بعده الإنجليزي، والباقي ورا «المزيد» اللي بيفتحهم في
/// نفس المكان (مش شيت تانية ولا صفحة). العربي والإنجليزي عمرهم ما يبقوا
/// جوه المجموعة المخفية، حتى لو الفيديو فيه عشرين لغة.
///
/// الشكل نفسه (الصف، العلامة، الهامش) بيفضل مسؤولية الشاشة: الودجت دي
/// بتاخد باني الصف من بره، فكل شاشة بتحتفظ بشكلها بالظبط.
class SubtitleLanguageList extends StatefulWidget {
  const SubtitleLanguageList({
    super.key,
    required this.tracks,
    required this.rowBuilder,
    required this.moreRowBuilder,
  });

  final List<SubtitleTrack> tracks;

  /// صف لغة واحدة.
  final Widget Function(BuildContext context, SubtitleTrack track) rowBuilder;

  /// صف «المزيد» / «أقل». [expanded] حالة القايمة دلوقتي.
  final Widget Function(
    BuildContext context,
    bool expanded,
    VoidCallback onTap,
  ) moreRowBuilder;

  @override
  State<SubtitleLanguageList> createState() => _SubtitleLanguageListState();
}

class _SubtitleLanguageListState extends State<SubtitleLanguageList> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final ordered = orderedSubtitleTracks(widget.tracks);
    final basic = basicSubtitleTracks(widget.tracks);
    final basicIds = basic.map((track) => track.id).toSet();
    final extra = <SubtitleTrack>[
      for (final track in ordered)
        if (!basicIds.contains(track.id)) track,
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (final track in basic) widget.rowBuilder(context, track),
        if (extra.isNotEmpty && !_expanded)
          widget.moreRowBuilder(
            context,
            false,
            () => setState(() => _expanded = true),
          ),
        if (_expanded)
          for (final track in extra) widget.rowBuilder(context, track),
        if (extra.isNotEmpty && _expanded)
          widget.moreRowBuilder(
            context,
            true,
            () => setState(() => _expanded = false),
          ),
      ],
    );
  }
}
