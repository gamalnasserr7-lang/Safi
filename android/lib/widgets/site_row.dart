import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class SiteRow extends StatelessWidget {
  const SiteRow({super.key});

  static const _sites = <({String name, Color color, String glyph})>[
    (name: 'YouTube', color: Color(0xFFFF2D2D), glyph: '▶'),
    (name: 'Facebook', color: Color(0xFF1877F2), glyph: 'f'),
    (name: 'TikTok', color: Color(0xFF16181A), glyph: '♪'),
    (name: 'Instagram', color: Color(0xFFE1306C), glyph: '◎'),
    (name: 'X', color: Color(0xFF16181A), glyph: 'X'),
    (name: 'المزيد', color: SafiColors.gold, glyph: '•••'),
  ];

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 74,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        itemCount: _sites.length,
        separatorBuilder: (_, _) => const SizedBox(width: 14),
        itemBuilder: (context, index) {
          final site = _sites[index];
          final isMore = index == _sites.length - 1;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: site.color,
                  shape: BoxShape.circle,
                  border: isMore ? null : Border.all(color: const Color(0x33FFFFFF)),
                ),
                alignment: Alignment.center,
                child: Text(
                  site.glyph,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: isMore ? const Color(0xFF161616) : Colors.white,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(site.name, style: const TextStyle(fontSize: 10, color: SafiColors.muted)),
            ],
          );
        },
      ),
    );
  }
}
