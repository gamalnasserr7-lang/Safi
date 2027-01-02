/// قايمة الاقتراحات تحت شريط البحث: أيقونة بحث للاقتراح الحيّ، وساعة لآخر
/// بحث، والجزء اللي المستخدم كتبه غامق، وسهم بيحط الاقتراح في الحقل من غير
/// ما يبحث (عشان يكمّل كتابة).
library;

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

class SearchSuggestions extends StatelessWidget {
  const SearchSuggestions({
    super.key,
    required this.items,
    required this.query,
    required this.onPick,
    required this.onInsert,
    this.recent = false,
    this.maxHeight = 260,
  });

  final List<String> items;

  /// اللي المستخدم كتبه: بيتعلّم غامق جوه كل اقتراح.
  final String query;

  /// دوسة على الصف: بيحط النص ويبحث.
  final ValueChanged<String> onPick;

  /// سهم الإدراج: بيحط النص في الحقل من غير بحث.
  final ValueChanged<String> onInsert;

  /// القايمة دي آخر عمليات بحث محلية (أيقونة ساعة بدل بحث).
  final bool recent;

  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Material(
      color: Colors.transparent,
      child: Container(
        constraints: BoxConstraints(maxHeight: maxHeight),
        decoration: BoxDecoration(
          color: const Color(0xF21A1B1E),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: SafiColors.gold.withValues(alpha: 0.25)),
          boxShadow: const [
            BoxShadow(color: Color(0x66000000), blurRadius: 18, offset: Offset(0, 8)),
          ],
        ),
        child: ListView.builder(
          key: const ValueKey<String>('suggestions-list'),
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(vertical: 4),
          itemCount: items.length,
          itemBuilder: (context, index) {
            final text = items[index];
            return InkWell(
              key: ValueKey<String>('suggestion-$index'),
              onTap: () => onPick(text),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 9, 6, 9),
                child: Row(
                  children: [
                    Icon(
                      recent ? Icons.history_rounded : Icons.search_rounded,
                      size: 16,
                      color: recent ? SafiColors.muted : SafiColors.gold,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Directionality(
                        // اتجاه النص نفسه: عربي من اليمين، إنجليزي من الشمال.
                        textDirection: _directionOf(text),
                        child: RichText(
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.start,
                          text: TextSpan(
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: SafiColors.text,
                            ),
                            children: _spans(text),
                          ),
                        ),
                      ),
                    ),
                    // سهم الإدراج: بيلف مع اتجاه الكتابة (عربي = شمال).
                    IconButton(
                      key: ValueKey<String>('suggestion-insert-$index'),
                      onPressed: () => onInsert(text),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                      icon: Transform.rotate(
                        angle: _directionOf(text) == TextDirection.rtl ? 3.14159 : 0,
                        child: const Icon(
                          Icons.north_west_rounded,
                          size: 15,
                          color: SafiColors.muted,
                        ),
                      ),
                      tooltip: 'حط الاقتراح في البحث',
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  /// الجزء اللي المستخدم كتبه غامق بلون الذهب، والباقي عادي.
  List<TextSpan> _spans(String text) {
    final typed = query.trim();
    if (typed.isEmpty) return <TextSpan>[TextSpan(text: text)];
    final lower = text.toLowerCase();
    final index = lower.indexOf(typed.toLowerCase());
    if (index < 0) return <TextSpan>[TextSpan(text: text)];
    return <TextSpan>[
      TextSpan(text: text.substring(0, index)),
      TextSpan(
        text: text.substring(index, index + typed.length),
        style: const TextStyle(
          fontWeight: FontWeight.w800,
          color: SafiColors.gold,
        ),
      ),
      TextSpan(text: text.substring(index + typed.length)),
    ];
  }

  static TextDirection _directionOf(String text) {
    final arabic = RegExp(r'[\u0600-\u06FF]').hasMatch(text);
    return arabic ? TextDirection.rtl : TextDirection.ltr;
  }
}
