import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';

/// شريط البحث: حبّة واحدة، حلقة ذهب رفيعة، ووهج خفيف تحتها.
class SearchField extends StatefulWidget {
  const SearchField({
    super.key,
    required this.onSubmitted,
    required this.onChanged,
    required this.busy,
    this.focusNode,
    this.textNotifier,
  });

  final ValueChanged<String> onSubmitted;
  final ValueChanged<String> onChanged;
  final bool busy;

  /// المؤشر: تبويب «يوتيوب» بيحطّه هنا، لأن البحث هو سطح يوتيوب في صافي.
  final FocusNode? focusNode;

  /// نص جاي من برّه (مشاركة أو «استخدم اللي في الحافظة»): الحقل بيعرضه،
  /// عشان الرابط اللي التطبيق شغّال عليه يبان مش يفضل الحقل فاضي.
  final ValueNotifier<String>? textNotifier;

  @override
  State<SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<SearchField> {
  final TextEditingController _controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    widget.focusNode?.addListener(_onFocus);
    widget.textNotifier?.addListener(_onExternalText);
    final seed = widget.textNotifier?.value ?? '';
    if (seed.isNotEmpty) _controller.text = seed;
  }

  /// نص من برّه: بيتحط في الحقل والمؤشر بيروح لآخره، ومابيتحركش لو هو نفسه
  /// (عشان الكتابة بإيد المستخدم ماتتقطعش).
  void _onExternalText() {
    final value = widget.textNotifier?.value ?? '';
    if (!mounted || value.isEmpty || value == _controller.text) return;
    _controller.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
  }

  @override
  void didUpdateWidget(SearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      oldWidget.focusNode?.removeListener(_onFocus);
      widget.focusNode?.addListener(_onFocus);
    }
    if (oldWidget.textNotifier != widget.textNotifier) {
      oldWidget.textNotifier?.removeListener(_onExternalText);
      widget.textNotifier?.addListener(_onExternalText);
    }
  }

  /// لو الحقل أخد المؤشر وهو مش ظاهر (المستخدم نازل تحت في الصفحة)، بنرجّع
  /// الشاشة له — الدوسة على «يوتيوب» لازم تودّيه لمكان الكتابة.
  void _onFocus() {
    final node = widget.focusNode;
    if (node == null || !node.hasFocus || !mounted) return;
    Scrollable.ensureVisible(
      context,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      alignment: 0.1,
    );
  }

  @override
  void dispose() {
    widget.focusNode?.removeListener(_onFocus);
    widget.textNotifier?.removeListener(_onExternalText);
    _controller.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim();
    if (text == null || text.isEmpty) return;
    _controller.text = text;
    widget.onChanged(text);
  }

  void _submit() {
    final value = _controller.text.trim();
    if (value.isEmpty) return;
    widget.onSubmitted(value);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 54,
      margin: const EdgeInsets.symmetric(horizontal: 18),
      padding: const EdgeInsets.fromLTRB(8, 0, 4, 0),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.055),
        borderRadius: BorderRadius.circular(SafiRadius.chip),
        border: Border.all(color: SafiColors.gold.withValues(alpha: 0.34)),
        boxShadow: [
          BoxShadow(
            color: SafiColors.gold.withValues(alpha: 0.10),
            blurRadius: 26,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          InkWell(
            onTap: widget.busy ? null : _submit,
            borderRadius: BorderRadius.circular(999),
            child: Container(
              width: 40,
              height: 40,
              decoration: const BoxDecoration(
                color: SafiColors.gold,
                shape: BoxShape.circle,
              ),
              child: widget.busy
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Color(0xFF14100A),
                      ),
                    )
                  : const Icon(
                      Icons.arrow_back_rounded,
                      size: 20,
                      color: Color(0xFF14100A),
                    ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              // المؤشر لازم يكون مربوط بالحقل فعلًا: تبويب «يوتيوب» وشريحة
              // يوتيوب بيعملوا requestFocus على النود ده، ولو مش مربوط
              // بالTextField النداء بيروح على حاجة مش موجودة — الدوسة تبقى
              // من غير أي أثر.
              focusNode: widget.focusNode,
              controller: _controller,
              onChanged: widget.onChanged,
              onSubmitted: (_) => _submit(),
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.right,
              style: const TextStyle(fontSize: 13, color: SafiColors.text),
              cursorColor: SafiColors.gold,
              decoration: const InputDecoration(
                isDense: true,
                border: InputBorder.none,
                hintText: 'الصق رابط أو ابحث',
                hintStyle: TextStyle(color: Color(0xFF7C7770), fontSize: 13),
              ),
            ),
          ),
          IconButton(
            onPressed: _paste,
            icon: const Icon(
              Icons.content_paste_rounded,
              size: 18,
              color: SafiColors.muted,
            ),
            tooltip: 'لصق',
          ),
        ],
      ),
    );
  }
}
