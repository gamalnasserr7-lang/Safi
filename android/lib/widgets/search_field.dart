import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';

class SearchField extends StatefulWidget {
  const SearchField({
    super.key,
    required this.onSubmitted,
    required this.onChanged,
    required this.busy,
  });

  final ValueChanged<String> onSubmitted;
  final ValueChanged<String> onChanged;
  final bool busy;

  @override
  State<SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<SearchField> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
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
      height: 52,
      margin: const EdgeInsets.symmetric(horizontal: 18),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: const Color(0xE6121214),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: SafiColors.line),
      ),
      child: Row(
        children: [
          InkWell(
            onTap: widget.busy ? null : _submit,
            borderRadius: BorderRadius.circular(999),
            child: Container(
              width: 38,
              height: 38,
              decoration: const BoxDecoration(color: SafiColors.gold, shape: BoxShape.circle),
              child: widget.busy
                  ? const Padding(
                      padding: EdgeInsets.all(11),
                      child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF141414)),
                    )
                  : const Icon(Icons.search, size: 20, color: Color(0xFF141414)),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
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
                hintText: 'ابحث أو الصق رابط التنزيل',
                hintStyle: TextStyle(color: Color(0xFF6F7278), fontSize: 13),
              ),
            ),
          ),
          IconButton(
            onPressed: _paste,
            icon: const Icon(Icons.content_paste_outlined, size: 18, color: SafiColors.muted),
            tooltip: 'لصق',
          ),
        ],
      ),
    );
  }
}
