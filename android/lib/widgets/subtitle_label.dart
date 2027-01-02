import 'package:material_ui/material_ui.dart';

import '../services/subtitles.dart';
import '../theme/app_theme.dart';

/// اسم الترجمة في قوايم الاختيار: الاسم العربي في سياق RTL، والاسم اللاتيني
/// في سياق LTR، و«تلقائية» عنصر لوحده.
///
/// قبل كده كان كله سلسلة واحدة («الإنجليزية · تلقائية»)، والخليط بيسيب
/// ترتيب الاتجاه يقلب الكلمة على حسب اللي جنبها.
class SubtitleTrackLabel extends StatelessWidget {
  const SubtitleTrackLabel({
    super.key,
    required this.track,
    this.style,
    this.showAuto = true,
    this.name,
  });

  /// اسم بديل للعرض. شيت الجودة بيعرض أسماء عربية، وقايمة التنزيلات بتعرض
  /// اسم اللغة زي ما هو.
  final String? name;

  final SubtitleTrack track;
  final TextStyle? style;
  final bool showAuto;

  static bool _isLatin(String text) =>
      RegExp('[A-Za-z]').hasMatch(text);

  @override
  Widget build(BuildContext context) {
    final label = name ?? pickerTrackName(track);
    final base = style ??
        const TextStyle(fontSize: 14, color: SafiColors.text);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Flexible(
          child: Directionality(
            textDirection:
                _isLatin(label) ? TextDirection.ltr : TextDirection.rtl,
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: base,
            ),
          ),
        ),
        if (showAuto && track.auto) ...[
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 5, end: 3),
            child: Text(
              '·',
              style: base.copyWith(fontSize: 11, color: SafiColors.muted),
            ),
          ),
          Text(
            'تلقائية',
            style: base.copyWith(color: SafiColors.muted),
          ),
        ],
      ],
    );
  }
}
